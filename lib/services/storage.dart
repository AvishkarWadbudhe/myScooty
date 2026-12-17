import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// Small, private preferences store. PINs live only on this device and are
/// never logged or exported.
class Storage {
  Storage(this._prefs);

  final SharedPreferences _prefs;

  static Future<Storage> open() async {
    return Storage(await SharedPreferences.getInstance());
  }

  bool get onboardingDone => _prefs.getBool('onboarding_done') ?? false;
  Future<void> setOnboardingDone(bool value) =>
      _prefs.setBool('onboarding_done', value);

  String? get activeScooterId => _prefs.getString('active_scooter');
  Future<void> setActiveScooterId(String? id) async {
    if (id == null) {
      await _prefs.remove('active_scooter');
    } else {
      await _prefs.setString('active_scooter', id);
    }
  }

  List<SavedScooter> get scooters {
    final raw = _prefs.getString('scooters');
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => SavedScooter.fromJson((e as Map).cast<String, Object?>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> setScooters(List<SavedScooter> scooters) => _prefs.setString(
    'scooters',
    jsonEncode(scooters.map((s) => s.toJson()).toList()),
  );

  List<Ride> get rides {
    final raw = _prefs.getString('rides');
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => Ride.fromJson((e as Map).cast<String, Object?>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> setRides(List<Ride> rides) => _prefs.setString(
    'rides',
    jsonEncode(rides.map((r) => r.toJson()).toList()),
  );

  List<ChargingSession> get chargingSessions {
    final raw = _prefs.getString('charging_sessions');
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map(
            (e) => ChargingSession.fromJson((e as Map).cast<String, Object?>()),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> setChargingSessions(List<ChargingSession> sessions) =>
      _prefs.setString(
        'charging_sessions',
        jsonEncode(sessions.map((s) => s.toJson()).toList()),
      );

  Set<Feature> get disabledFeatures {
    final raw = _prefs.getStringList('features_off');
    if (raw == null) return {};
    return Feature.values.where((f) => raw.contains(f.name)).toSet();
  }

  Future<void> setDisabledFeatures(Set<Feature> features) => _prefs
      .setStringList('features_off', features.map((f) => f.name).toList());

  Set<AppAlert> get disabledAlerts {
    final raw = _prefs.getStringList('alerts_off');
    if (raw == null) {
      // Defaults: everything on except charge-stop and message-sender.
      return {AppAlert.chargeStopped, AppAlert.messageSender};
    }
    return AppAlert.values.where((a) => raw.contains(a.name)).toSet();
  }

  Future<void> setDisabledAlerts(Set<AppAlert> alerts) =>
      _prefs.setStringList('alerts_off', alerts.map((a) => a.name).toList());

  bool get displaySetupDone => _prefs.getBool('display_setup_done') ?? false;
  Future<void> setDisplaySetupDone(bool value) =>
      _prefs.setBool('display_setup_done', value);

  int get chargeTarget => _prefs.getInt('charge_target') ?? 80;
  Future<void> setChargeTarget(int value) =>
      _prefs.setInt('charge_target', value);

  ParkedSpot? get parkedSpot {
    final raw = _prefs.getString('parked_spot');
    if (raw == null) return null;
    try {
      return ParkedSpot.fromJson(
        (jsonDecode(raw) as Map).cast<String, Object?>(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> setParkedSpot(ParkedSpot? spot) async {
    if (spot == null) {
      await _prefs.remove('parked_spot');
    } else {
      await _prefs.setString('parked_spot', jsonEncode(spot.toJson()));
    }
  }

  double get defaultKmPerPercent => 1.12;

  // ---------------------------------------------------------------- backup

  static const backupFormat = 'myscooty-backup';
  static const backupVersion = 1;

  /// A portable, human-readable backup. Bluetooth PINs are deliberately left
  /// out; pairing data stays on the device this backup was created on.
  String exportBackupJson() {
    final payload = <String, Object?>{
      'format': backupFormat,
      'version': backupVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'data': {
        'rides': rides.map((ride) => ride.toJson()).toList(),
        'chargingSessions': chargingSessions
            .map((session) => session.toJson())
            .toList(),
        'parkedSpot': parkedSpot?.toJson(),
        'settings': _backupSettings(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Map<String, Object?> _backupSettings() {
    return {
      'onboarding_done': onboardingDone,
      'active_scooter': activeScooterId,
      'scooters': scooters.map(_scooterBackupJson).toList(),
      'features_off': disabledFeatures.map((f) => f.name).toList(),
      'alerts_off': disabledAlerts.map((a) => a.name).toList(),
      'display_setup_done': displaySetupDone,
      'charge_target': chargeTarget,
      'theme_mode': themeMode.name,
      'accent_theme': accentTheme.name,
      'gradient_theme': gradients,
      'ride_mode_override': rideModeOverride,
      'odometer_base_km': odometerBaseKm,
      'odometer_base_at': odometerBaseAt,
    };
  }

  static Map<String, Object?> _scooterBackupJson(SavedScooter scooter) {
    final json = scooter.toJson();
    json.remove('pin');
    return json;
  }

  /// Restores a backup written by [exportBackupJson]. Missing sections are
  /// left alone; malformed ones are rejected before any change is written to
  /// local storage.
  Future<void> importBackupJson(String raw) async {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('This is not a MyScooty backup');
    }
    final root = decoded.cast<String, Object?>();
    if (root['format'] != backupFormat) {
      throw const FormatException('This is not a MyScooty backup');
    }
    final version = root['version'];
    if (version is! int || version < 1 || version > backupVersion) {
      throw const FormatException('Unsupported backup version');
    }
    final data = (root['data'] as Map?)?.cast<String, Object?>() ?? const {};
    final settings =
        (data['settings'] as Map?)?.cast<String, Object?>() ?? const {};

    final existingPins = <String, String?>{
      for (final scooter in scooters) scooter.id: scooter.pin,
    };

    List<Ride>? restoredRides;
    if (data.containsKey('rides')) {
      restoredRides = _mapList(
        data['rides'],
        'rides',
      ).map((e) => Ride.fromJson(e)).toList();
    }
    List<ChargingSession>? restoredSessions;
    if (data.containsKey('chargingSessions')) {
      restoredSessions = _mapList(
        data['chargingSessions'],
        'chargingSessions',
      ).map((e) => ChargingSession.fromJson(e)).toList();
    }
    ParkedSpot? restoredParked;
    var hasParkedSpot = false;
    if (data.containsKey('parkedSpot')) {
      hasParkedSpot = true;
      final spot = data['parkedSpot'];
      if (spot != null) {
        if (spot is! Map) {
          throw const FormatException('Invalid parked location in backup');
        }
        restoredParked = ParkedSpot.fromJson(spot.cast<String, Object?>());
      }
    }

    bool? onboarding;
    String? activeScooter;
    var hasActiveScooter = false;
    List<SavedScooter>? restoredScooters;
    Set<Feature>? restoredFeatures;
    Set<AppAlert>? restoredAlerts;
    bool? displaySetup;
    int? chargeTargetValue;
    AppThemeMode? restoredTheme;
    AccentTheme? restoredAccent;
    bool? restoredGradients;
    String? restoredRideMode;
    var hasRideMode = false;
    double? odometerKm;
    int? odometerAt;

    if (settings.containsKey('onboarding_done')) {
      onboarding = settings['onboarding_done'] as bool? ?? false;
    }
    if (settings.containsKey('active_scooter')) {
      hasActiveScooter = true;
      activeScooter = settings['active_scooter'] as String?;
    }
    if (settings.containsKey('scooters')) {
      restoredScooters = _mapList(settings['scooters'], 'scooters').map((e) {
        final scooter = SavedScooter.fromJson(e);
        return scooter.copyWith(pin: existingPins[scooter.id]);
      }).toList();
    }
    if (settings.containsKey('features_off')) {
      restoredFeatures = _names(settings['features_off'], Feature.values);
    }
    if (settings.containsKey('alerts_off')) {
      restoredAlerts = _names(settings['alerts_off'], AppAlert.values);
    }
    if (settings.containsKey('display_setup_done')) {
      displaySetup = settings['display_setup_done'] as bool? ?? false;
    }
    if (settings.containsKey('charge_target')) {
      chargeTargetValue = (settings['charge_target'] as num?)?.toInt();
    }
    if (settings.containsKey('theme_mode')) {
      final raw = settings['theme_mode'] as String?;
      restoredTheme = AppThemeMode.values.firstWhere(
        (value) => value.name == raw,
        orElse: () => AppThemeMode.system,
      );
    }
    if (settings.containsKey('accent_theme')) {
      final raw = settings['accent_theme'] as String?;
      restoredAccent = AccentTheme.values.firstWhere(
        (value) => value.name == raw,
        orElse: () => AccentTheme.defaultAccent,
      );
    }
    if (settings.containsKey('gradient_theme')) {
      restoredGradients = settings['gradient_theme'] as bool? ?? true;
    }
    if (settings.containsKey('ride_mode_override')) {
      hasRideMode = true;
      restoredRideMode = settings['ride_mode_override'] as String?;
    }
    if (settings.containsKey('odometer_base_km')) {
      odometerKm = (settings['odometer_base_km'] as num?)?.toDouble();
    }
    if (settings.containsKey('odometer_base_at')) {
      odometerAt = (settings['odometer_base_at'] as num?)?.toInt();
    }

    if (restoredRides != null) await setRides(restoredRides);
    if (restoredSessions != null) await setChargingSessions(restoredSessions);
    if (hasParkedSpot) await setParkedSpot(restoredParked);
    if (onboarding != null) await setOnboardingDone(onboarding);
    if (hasActiveScooter) await setActiveScooterId(activeScooter);
    if (restoredScooters != null) await setScooters(restoredScooters);
    if (restoredFeatures != null) await setDisabledFeatures(restoredFeatures);
    if (restoredAlerts != null) await setDisabledAlerts(restoredAlerts);
    if (displaySetup != null) await setDisplaySetupDone(displaySetup);
    if (chargeTargetValue != null) await setChargeTarget(chargeTargetValue);
    if (restoredTheme != null) await setThemeMode(restoredTheme);
    if (restoredAccent != null) await setAccentTheme(restoredAccent);
    if (restoredGradients != null) await setGradients(restoredGradients);
    if (hasRideMode) await setRideModeOverride(restoredRideMode);
    if (odometerKm != null && odometerAt != null) {
      await setOdometerBase(
        odometerKm,
        DateTime.fromMillisecondsSinceEpoch(odometerAt),
      );
    }
  }

  static List<Map<String, Object?>> _mapList(Object? value, String field) {
    final list = value as List?;
    if (list == null) throw FormatException('Invalid $field in backup');
    return list.map((entry) {
      if (entry is! Map) throw FormatException('Invalid $field in backup');
      return entry.cast<String, Object?>();
    }).toList();
  }

  static Set<T> _names<T extends Enum>(Object? value, List<T> values) {
    final list = value as List?;
    if (list == null) throw const FormatException('Invalid settings in backup');
    final names = list.map((e) => e as String? ?? '').toSet();
    return values.where((value) => names.contains(value.name)).toSet();
  }

  // ---------------------------------------------------------------- appearance

  AppThemeMode get themeMode {
    final raw = _prefs.getString('theme_mode');
    return AppThemeMode.values.firstWhere(
      (mode) => mode.name == raw,
      orElse: () => AppThemeMode.system,
    );
  }

  Future<void> setThemeMode(AppThemeMode mode) =>
      _prefs.setString('theme_mode', mode.name);

  AccentTheme get accentTheme {
    final raw = _prefs.getString('accent_theme');
    return AccentTheme.values.firstWhere(
      (accent) => accent.name == raw,
      orElse: () => AccentTheme.defaultAccent,
    );
  }

  Future<void> setAccentTheme(AccentTheme accent) =>
      _prefs.setString('accent_theme', accent.name);

  bool get gradients => _prefs.getBool('gradient_theme') ?? true;
  Future<void> setGradients(bool value) =>
      _prefs.setBool('gradient_theme', value);

  // ---------------------------------------------------------------- odometer and mode

  String? get rideModeOverride => _prefs.getString('ride_mode_override');
  Future<void> setRideModeOverride(String? mode) async {
    if (mode == null) {
      await _prefs.remove('ride_mode_override');
    } else {
      await _prefs.setString('ride_mode_override', mode);
    }
  }

  double get odometerBaseKm => _prefs.getDouble('odometer_base_km') ?? 0;
  int? get odometerBaseAt => _prefs.getInt('odometer_base_at');

  Future<void> setOdometerBase(double km, DateTime at) async {
    await _prefs.setDouble('odometer_base_km', km);
    await _prefs.setInt('odometer_base_at', at.millisecondsSinceEpoch);
  }
}
