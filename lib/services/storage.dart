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
      orElse: () => AccentTheme.ember,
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
