import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../logic/ble_address.dart';
import '../logic/ride_math.dart';
import '../models/models.dart';
import '../services/ble_foreground_service.dart';
import '../services/nav_bridge.dart';
import '../services/ride_tracker.dart';
import '../services/storage.dart';
import '../services/vida_ble_service.dart';
import '../services/vida_protocol.dart';

/// Why location recording is unavailable, if it is.
enum LocationSetup { checking, ready, permissionOff, serviceOff }

/// The single app-wide state object. Screens read values from here and call
/// actions here.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState._(this._storage);

  final Storage _storage;
  late final VidaBleService _ble;
  late final BleForegroundService _fg;
  late final RideTracker _tracker;
  final NavBridge _navBridge = NavBridge();
  Timer? _timer;
  StreamSubscription<PhoneEvent>? _phoneSub;

  static Future<AppState> create() async {
    final storage = await Storage.open();
    final state = AppState._(storage);
    await state._init();
    return state;
  }

  // ---------------------------------------------------------------- persisted settings

  bool _onboardingDone = false;
  bool get onboardingDone => _onboardingDone;

  List<SavedScooter> _scooters = [];
  List<SavedScooter> get scooters => List.unmodifiable(_scooters);
  String? _activeScooterId;
  String? get activeScooterId => _activeScooterId;

  SavedScooter? get activeScooter {
    for (final scooter in _scooters) {
      if (scooter.id == _activeScooterId) return scooter;
    }
    return _scooters.isEmpty ? null : _scooters.first;
  }

  String get scooterName => activeScooter?.name ?? 'My scooter';
  String? get scooterBleName => activeScooter?.bleName ?? _deviceName;

  Set<Feature> _disabledFeatures = {};
  bool isEnabled(Feature feature) => !_disabledFeatures.contains(feature);

  Set<AppAlert> _disabledAlerts = {
    AppAlert.chargeStopped,
    AppAlert.messageSender,
  };
  bool alertEnabled(AppAlert alert) => !_disabledAlerts.contains(alert);

  bool _displaySetupDone = false;
  bool get displaySetupDone => _displaySetupDone;

  int _chargeTarget = 80;
  int get chargeTarget => _chargeTarget;
  ParkedSpot? _parkedSpot;

  AppThemeMode _themeMode = AppThemeMode.system;
  AppThemeMode get themeMode => _themeMode;

  AccentTheme _accentTheme = AccentTheme.defaultAccent;
  AccentTheme get accentTheme => _accentTheme;

  bool _useGradients = true;
  bool get useGradients => _useGradients;

  RideMode? _rideModeOverride;
  bool get rideModeIsAuto => _rideModeOverride == null;

  double _odometerBaseKm = 0;
  int? _odometerBaseAt;

  // ---------------------------------------------------------------- live link

  LinkPhase _linkPhase = LinkPhase.idle;
  LinkPhase get linkPhase => _linkPhase;
  bool _reconnecting = false;
  bool get reconnecting => _reconnecting;
  String? _linkError;
  String? get linkError => _linkError;
  String? _deviceName;
  String? get deviceName => _deviceName;
  bool _linkLive = false;
  bool get linkLive => _linkLive;

  /// Last time a validated telemetry frame (BMS or vehicle state) arrived.
  /// While the link stays up but frames stop, readings become stale instead of
  /// being shown as live.
  DateTime? _lastTelemetryAt;
  DateTime? get lastTelemetryAt => _lastTelemetryAt;
  static const Duration telemetryStaleAfter = Duration(seconds: 5);
  bool get telemetryStale =>
      _lastTelemetryAt == null ||
      _now.difference(_lastTelemetryAt!) > telemetryStaleAfter;

  /// Android owns the link, GPS ride and parked spot in a foreground service
  /// while this is true. The in-app tracker stays idle so data is never written
  /// twice or overwritten with a stale in-memory list.
  bool _serviceOwnsRides = false;

  bool get connected => _linkPhase == LinkPhase.ready;
  bool get linked => connected;

  /// True when the rider pressed Disconnect in this session; auto-connect
  /// respects that until the app is opened again.
  bool _userDisconnected = false;

  int _sweepToken = 0;
  int get sweepToken => _sweepToken;

  final List<String> _logLines = [];
  List<String> get logLines => List.unmodifiable(_logLines);

  /// Raw app ↔ scooter traffic plus app milestones for the diagnostics screen.
  static const maxFrames = 1200;
  final List<BleFrame> _frames = [];
  List<BleFrame> get frames => List.unmodifiable(_frames);
  bool _captureFrames = true;
  bool get captureFrames => _captureFrames;
  Map<String, String> _tcuInfo = {};
  Map<String, String> get tcuInfo => Map.unmodifiable(_tcuInfo);

  /// Last notification-derived cue, without the caller name or song title.
  String? _lastPhoneEvent;
  String? get lastPhoneEvent => _lastPhoneEvent;
  DateTime? _lastPhoneEventAt;
  DateTime? get lastPhoneEventAt => _lastPhoneEventAt;

  /// Last raw frame for each stats tag seen on 0x0402.
  final Map<int, StatsSnapshot> _stats = {};
  List<StatsSnapshot> get stats {
    final values = _stats.values.toList()
      ..sort((a, b) => a.tag.compareTo(b.tag));
    return List.unmodifiable(values);
  }

  // ---------------------------------------------------------------- shown telemetry

  BatterySnapshot _battery = const BatterySnapshot();
  BatterySnapshot get battery => _battery;

  /// The BMS status nibble flickers through transient values, so charging is
  /// also inferred from a sustained SOC rise while the scooter is not moving.
  bool _chargingByTrend = false;
  bool get chargingByTrend => _chargingByTrend;
  bool _rawCharging = false;
  int _chargingFrames = 0;
  final List<({DateTime at, double soc})> _socHistory = [];

  VehicleStatus _vehicle = const VehicleStatus();
  VehicleStatus get vehicle => _vehicle;

  /// Protocol-level telemetry snapshot. Unknown values remain null and the
  /// snapshot carries its source and confidence rather than fabricating data.
  VidaTelemetry get telemetry {
    PackSnapshot? pack(PackSnapshot p) => p.updatedAt > 0 ? p : null;
    final hasEcuData =
        _battery.hasData ||
        _vehicle.rideModeCode != null ||
        _vehicle.speedLimitKmh != null ||
        _vehicle.ignitionOn != null;
    return VidaTelemetry(
      connected: connected && _linkLive,
      lastUpdated: _lastTelemetryAt,
      batteryChargePercent: _battery.socOrPackAverage,
      batteryHealthPercent: _battery.health,
      batteryTemperatureC: _battery.temperatureC,
      batteryVoltageV: null,
      batteryCurrentA: null,
      pack1: pack(_battery.front),
      pack2: pack(_battery.rear),
      speedKmh: _gpsSpeed,
      odometerKm: odometerKm,
      rideMode: reportedRideMode,
      estimatedRangeKm: _range?.km,
      charging: _battery.charging || _chargingByTrend,
      chargeTimeRaw: _battery.chargeTimeRaw,
      source: hasEcuData
          ? VidaTelemetrySource.ecuReported
          : VidaTelemetrySource.locallyCalculated,
      confidence: _battery.hasData
          ? VidaConfidence.reference
          : VidaConfidence.unconfirmed,
    );
  }

  RangeEstimate? _range;
  RangeEstimate? get range => _range;

  RideState _realRide = const RideState();
  RideState get ride => _realRide;

  NavPreview _nav = const NavPreview();
  NavPreview get nav => _nav;

  MediaState? _media;
  MediaState? get media => _media;

  CallState _call = const CallState();
  CallState get call => _call;

  double _gpsSpeed = 0;
  double get speedKmh => _gpsSpeed;

  bool _appInForeground = true;
  LocationSetup _locationSetup = LocationSetup.checking;
  LocationSetup get locationSetup => _locationSetup;
  bool get locationReady => _locationSetup == LocationSetup.ready;
  GeoPoint? _lastLocation;
  GeoPoint? get lastLocation => _lastLocation;
  DateTime? _lastLocationAt;
  DateTime? get lastLocationAt => _lastLocationAt;

  DateTime _now = DateTime.now();
  DateTime get now => _now;

  DriveState get driveState => DriveState.of(
    _battery.total.status,
    _battery.charging || _chargingByTrend || (ride.charging != null),
  );

  bool get ignitionOn => _vehicle.ignitionOn ?? false;

  bool get handleLocked => _vehicle.handleLocked ?? false;

  /// Riding mode used for the range estimate: the rider's override first, then
  /// the speed limit reported by the scooter, then the raw mode nibble.
  RideMode? get reportedRideMode =>
      _rideModeOverride ??
      RideMode.fromSpeedLimit(_vehicle.speedLimitKmh) ??
      RideMode.fromRaw(_vehicle.rideModeCode);

  RideMode get rideMode => reportedRideMode ?? RideMode.eco;

  /// Odometer shown on the cluster. The Vida protocol does not expose one, so
  /// fall back to a calibrated base plus the distance recorded on this phone.
  double get odometerKm {
    final reported = _vehicle.odometerKm;
    if (reported != null) return reported;
    final baseAt = _odometerBaseAt;
    var meters = 0.0;
    for (final ride in _realRides) {
      if (baseAt == null || ride.start.millisecondsSinceEpoch >= baseAt) {
        meters += ride.distanceM;
      }
    }
    if (ride.riding) meters += ride.distanceM;
    return _odometerBaseKm + meters / 1000;
  }

  bool get odometerIsRecorded => _vehicle.odometerKm == null;

  // ---------------------------------------------------------------- rides and history

  List<Ride> _realRides = [];
  List<ChargingSession> _realSessions = [];

  List<Ride> get rides => _realRides;
  List<ChargingSession> get chargingSessions => _realSessions;
  List<TelemetryPoint> get telemetryPoints => const [];

  Ride? get lastRide => rides.isEmpty ? null : rides.first;

  RideTotals get weekTotals {
    final cutoff = _now.subtract(const Duration(days: 7));
    return totalsOf(rides.where((r) => r.start.isAfter(cutoff)).toList());
  }

  RideTotals get todayTotals {
    final start = DateTime(_now.year, _now.month, _now.day);
    return totalsOf(rides.where((r) => r.start.isAfter(start)).toList());
  }

  double get todayMeters =>
      todayTotals.distanceM + (ride.riding ? ride.distanceM : 0);

  LearnedEfficiency get efficiency => learnEfficiency(rides);

  ParkedSpot? get parkedSpot => _parkedSpot;

  // ---------------------------------------------------------------- init

  void _loadPersisted() {
    _onboardingDone = _storage.onboardingDone;
    _disabledFeatures = _storage.disabledFeatures;
    _disabledAlerts = _storage.disabledAlerts;
    _displaySetupDone = _storage.displaySetupDone;
    _chargeTarget = _storage.chargeTarget;
    _parkedSpot = _storage.parkedSpot;
    _themeMode = _storage.themeMode;
    _accentTheme = _storage.accentTheme;
    _useGradients = _storage.gradients;
    _rideModeOverride = _storedRideMode(_storage.rideModeOverride);
    _odometerBaseKm = _storage.odometerBaseKm;
    _odometerBaseAt = _storage.odometerBaseAt;
    _scooters = _storage.scooters;
    _activeScooterId =
        _storage.activeScooterId ??
        (_scooters.isEmpty ? null : _scooters.first.id);
    _realRides = _storage.rides;
    _realSessions = _storage.chargingSessions;
  }

  Future<void> _init() async {
    _loadPersisted();

    _ble = VidaBleService(
      onLink: _onLink,
      onBattery: _onBattery,
      onVehicle: _onVehicle,
      onLog: _log,
      onInfo: (info) {
        _tcuInfo = info;
        notifyListeners();
      },
      onFrame: _appendFrame,
      onStats: _onStats,
      onButton: _onHandlebar,
    );
    _fg = BleForegroundService(onEvent: _onForegroundEvent);
    _fg.listen();
    _tracker = RideTracker(
      onLocation: _onLocationFix,
      onPoint: _onGpsPoint,
      onState: (state) {
        if (_serviceOwnsRides) return;
        _realRide = state;
        notifyListeners();
      },
      onError: _log,
    );
    _phoneSub = _navBridge.events.listen(_onPhoneEvent);
    unawaited(refreshNotificationAccess());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addObserver(this);
    // Let the first frame land so permission prompts do not overlap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_prepareLocation(requestPermission: true));
      unawaited(_syncForegroundService());
    });
  }

  /// Connects to the saved scooter once the app is open, unless the rider
  /// disconnected by hand in this session.
  Future<void> _autoConnectOnOpen() async {
    if (!_onboardingDone ||
        _userDisconnected ||
        !isEnabled(Feature.autoConnect) ||
        activeScooter == null ||
        _linkPhase != LinkPhase.idle) {
      return;
    }
    await connectActive();
  }

  /// Reconnects the UI to a service started in an earlier session, or starts
  /// the auto-connect flow when no service is running.
  Future<void> _syncForegroundService() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final status = await _fg.status();
    if (status['running'] == true) {
      _serviceOwnsRides = true;
      _userDisconnected = false;
      _onLink(
        _phaseFrom(status['phase'] as String?),
        deviceName: status['deviceName'] as String?,
      );
      await _reloadPersisted();
      await _fg.replay();
      await _pushCuesToService();
      return;
    }
    if (_serviceOwnsRides) {
      _serviceOwnsRides = false;
      await _reloadPersisted();
    }
    unawaited(_autoConnectOnOpen());
  }

  /// The service writes rides and the parked spot straight to the preferences
  /// the app reads. Reload before showing them so the plugin's in-memory cache
  /// cannot hide a ride recorded while the UI was paused.
  Future<void> _reloadPersisted() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Read the preference file from the platform: the service writes to it
      // directly, so the legacy SharedPreferences cache in Dart can be stale.
      final stored = await _fg.storedData();
      final rawRides = stored['rides'];
      if (rawRides is String) {
        try {
          final decoded = jsonDecode(rawRides) as List;
          _realRides = decoded
              .map((raw) => Ride.fromJson((raw as Map).cast<String, Object?>()))
              .toList();
        } catch (_) {
          // Keep the last known list if a native write was mid-flight.
        }
      }
      final rawSpot = stored['parkedSpot'];
      if (rawSpot is String) {
        try {
          _parkedSpot = ParkedSpot.fromJson(
            (jsonDecode(rawSpot) as Map).cast<String, Object?>(),
          );
        } catch (_) {
          // Keep the last known spot if the value is malformed.
        }
      }
    } else {
      _realRides = _storage.rides;
      _parkedSpot = _storage.parkedSpot;
    }
    _realSessions = _storage.chargingSessions;
    notifyListeners();
  }

  static LinkPhase _phaseFrom(String? phase) => switch (phase) {
    'ready' => LinkPhase.ready,
    'connecting' => LinkPhase.connecting,
    _ => LinkPhase.idle,
  };

  static BleFrameDirection _directionFrom(String? direction) =>
      switch (direction) {
        'tx' => BleFrameDirection.tx,
        'rx' => BleFrameDirection.rx,
        _ => BleFrameDirection.event,
      };

  Future<void> _pushCuesToService({bool force = false}) async {
    if (!force && !_serviceOwnsRides) return;
    await _fg.setCues(
      batteryBars: barCount((_battery.socOrPackAverage ?? 0).round()),
      signalLevel: 4,
      callCode: switch (_call.phase) {
        CallPhase.idle => 0,
        CallPhase.ringing => 1,
        CallPhase.active => 3,
        CallPhase.ended => 4,
      },
      callDurationS: _call.durationS(_now),
      unread: 0,
      missedCalls: 0,
    );
  }

  /// Cluster frames are still built here with `vida_protocol.dart`; the service
  /// only writes the bytes to the GATT link it owns.
  Future<void> _writeService(String uuid, List<int> bytes) async {
    if (_serviceOwnsRides) await _fg.write(uuid, bytes);
  }

  Future<void> _sendNav(NavPreview preview) async {
    if (_serviceOwnsRides) {
      await _writeService('0303', vidaNavFrame(preview));
    } else {
      _ble.sendNav(preview);
    }
  }

  Future<void> _sendMusic(MediaState? media) async {
    if (!_serviceOwnsRides) {
      _ble.sendMusic(media);
      return;
    }
    if (media == null) {
      await _fg.write('0305', List<int>.filled(28, 0));
      await _fg.write(
        '0304',
        vidaMusicState(playing: false, sessionActive: false),
      );
      return;
    }
    await _fg.write(
      '0304',
      vidaMusicState(
        playing: media.playing,
        progressPercent: (media.progressFraction * 100).round(),
      ),
    );
    await _fg.write('0305', vidaSong(media.title, media.artist));
  }

  Future<void> _setCallState(CallState call) async {
    if (!_serviceOwnsRides) {
      _ble.setCallState(call);
      return;
    }
    await _fg.write('0302', vidaCaller(call.inCall ? call.name : ''));
    await _pushCuesToService();
  }

  /// Telemetry, ride and parking events from the Android foreground service.
  void _onForegroundEvent(Map<String, Object?> event) {
    switch (event['type']) {
      case 'state':
        final phase = _phaseFrom(event['phase'] as String?);
        final finished =
            phase == LinkPhase.idle && event['reconnecting'] != true;
        if (finished) _serviceOwnsRides = false;
        _onLink(
          phase,
          reconnecting: event['reconnecting'] == true,
          error: event['error'] as String?,
          deviceName: event['deviceName'] as String?,
        );
        if (finished) unawaited(_reloadPersisted());
      case 'log':
        _log(event['line'] as String? ?? '');
      case 'frame':
        _appendFrame(
          BleFrame(
            at: DateTime.fromMillisecondsSinceEpoch(
              (event['at'] as num?)?.toInt() ??
                  DateTime.now().millisecondsSinceEpoch,
            ),
            direction: _directionFrom(event['direction'] as String?),
            label: event['label'] as String? ?? '',
            bytes:
                (event['bytes'] as List?)
                    ?.map((byte) => (byte as num).toInt())
                    .toList() ??
                const <int>[],
            detail: event['detail'] as String? ?? '',
            isError: event['isError'] == true,
          ),
        );
      case 'stats':
        final tag = (event['tag'] as num?)?.toInt();
        final bytes = (event['bytes'] as List?)
            ?.map((byte) => (byte as num).toInt())
            .toList();
        if (tag == null || bytes == null) return;
        _onStats(tag, bytes);
        if (tag == VidaStatsTags.bms) {
          final decoded = decodeVidaBms(bytes);
          if (decoded != null) {
            _onBattery(batteryFromFrame(decoded, DateTime.now()));
          }
        }
      case 'vehicle':
        final bytes = (event['bytes'] as List?)
            ?.map((byte) => (byte as num).toInt())
            .toList();
        if (bytes != null) _onVehicle(decodeVidaVehicleState(bytes));
      case 'handlebar':
        final bytes = (event['bytes'] as List?)
            ?.map((byte) => (byte as num).toInt())
            .toList();
        if (bytes == null) return;
        final action = decodeHandlebar(bytes);
        if (action != null) _onHandlebar(action);
      case 'info':
        final raw = event['info'] as Map?;
        if (raw == null) return;
        _tcuInfo = {
          for (final entry in raw.entries) '${entry.key}': '${entry.value}',
        };
        notifyListeners();
      case 'location':
        final lat = (event['lat'] as num?)?.toDouble();
        final lng = (event['lng'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          _lastLocation = GeoPoint(lat, lng);
          _lastLocationAt = DateTime.fromMillisecondsSinceEpoch(
            (event['at'] as num?)?.toInt() ??
                DateTime.now().millisecondsSinceEpoch,
          );
        }
        _gpsSpeed = (event['speedKmh'] as num?)?.toDouble() ?? 0;
        final now = DateTime.now();
        if (_lastGpsNotify != null &&
            now.difference(_lastGpsNotify!).inSeconds < 1) {
          return;
        }
        _lastGpsNotify = now;
        notifyListeners();
      case 'ride':
        final started = (event['startedAt'] as num?)?.toInt();
        final distance = (event['distanceM'] as num?)?.toDouble() ?? 0;
        final duration = (event['durationS'] as num?)?.toInt() ?? 0;
        _realRide = ride.copyWith(
          riding: event['riding'] == true,
          distanceM: distance,
          durationS: duration,
          peakKmh: (event['peakKmh'] as num?)?.toDouble() ?? 0,
          avgKmh: duration > 0 ? distance / 1000 / (duration / 3600) : 0,
          socStart: (event['socStart'] as num?)?.toDouble(),
          startedAt: started == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(started),
          gpsFix: true,
          startPlace: _parkedSpot?.place ?? 'Start',
        );
        notifyListeners();
      case 'rideSaved':
      case 'parked':
        unawaited(_reloadPersisted());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      _appInForeground = false;
      if (_serviceOwnsRides) {
        // The foreground service keeps recording; it stops when the rider
        // disconnects or after one failed reconnect.
        unawaited(_pushCuesToService());
      } else {
        // Drop the in-app GATT link so the TCU can advertise again.
        _ble.disconnect(userInitiated: true, quiet: true);
      }
      unawaited(_tracker.dispose());
    } else if (state == AppLifecycleState.resumed) {
      _appInForeground = true;
      // The service may have saved a ride or moved the parked spot while we
      // were away; it may also have stopped after a failed reconnect.
      unawaited(_syncForegroundService());
      unawaited(refreshNotificationAccess());
      if (locationReady && !_serviceOwnsRides) {
        unawaited(_tracker.startMonitoring());
      }
      unawaited(_prepareLocation(requestPermission: false));
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Rides are recorded in the foreground. Avoid killing an active ride on a
      // transient lifecycle change; if recording is active we keep the stream.
      _appInForeground = false;
      if (!_serviceOwnsRides && !ride.riding && !_tracker.riding) {
        _tracker.stopMonitoring();
        _gpsSpeed = 0;
      }
    }
  }

  void _log(String line) {
    final stamp = DateTime.now();
    final text =
        '${stamp.hour.toString().padLeft(2, '0')}:${stamp.minute.toString().padLeft(2, '0')}:${stamp.second.toString().padLeft(2, '0')}  $line';
    _logLines.add(text);
    if (_logLines.length > 200) _logLines.removeAt(0);
    _appendFrame(
      BleFrame(
        at: stamp,
        direction: BleFrameDirection.event,
        label: line,
        isError: _isErrorLine(line),
      ),
    );
    notifyListeners();
  }

  void _appendFrame(BleFrame frame) {
    if (!_captureFrames) return;
    _frames.add(frame);
    if (_frames.length > maxFrames) _frames.removeAt(0);
  }

  static bool _isErrorLine(String line) {
    final text = line.toLowerCase();
    return text.contains('fail') ||
        text.contains('error') ||
        text.contains('lost') ||
        text.contains('unavailable') ||
        text.contains('offline') ||
        text.contains('couldn\'t');
  }

  /// Pauses or resumes raw frame capture. Existing frames are kept.
  void setFrameCapture(bool on) {
    if (_captureFrames == on) return;
    // Keep the toggle itself in the log, even when capture is being stopped.
    _appendFrame(
      BleFrame(
        at: DateTime.now(),
        direction: BleFrameDirection.event,
        label: on ? 'Capture resumed' : 'Capture paused',
      ),
    );
    _captureFrames = on;
    notifyListeners();
  }

  void clearFrames() {
    _frames.clear();
    _appendFrame(
      BleFrame(
        at: DateTime.now(),
        direction: BleFrameDirection.event,
        label: 'Log cleared',
      ),
    );
    notifyListeners();
  }

  // ---------------------------------------------------------------- ticking

  void _tick() {
    final now = DateTime.now();
    _now = now;
    if (_socHistory.isNotEmpty &&
        now.difference(_socHistory.last.at) > const Duration(seconds: 20)) {
      _socHistory.clear();
      _chargingByTrend = false;
    }
    if (ride.riding) {
      _realRide = ride.copyWith(
        durationS: ride.startedAt == null
            ? ride.durationS
            : now.difference(ride.startedAt!).inSeconds,
      );
    }
    if (_linkPhase == LinkPhase.ready) {
      _linkLive =
          _lastTelemetryAt != null &&
          now.difference(_lastTelemetryAt!) <= telemetryStaleAfter;
    }
    _maybeRecordRide(now);
    _estimateRealRange();
    if (_serviceOwnsRides && _now.second % 5 == 0) {
      unawaited(_pushCuesToService());
    }
    if (_media != null &&
        _media!.playing &&
        _media!.duration.inMilliseconds > 0) {
      final progress = _media!.progress + const Duration(seconds: 1);
      _media = _media!.copyWith(
        progress: progress > _media!.duration ? Duration.zero : progress,
      );
    }
    notifyListeners();
  }

  void _maybeRecordRide(DateTime now) {
    if (_serviceOwnsRides || !connected) return;
    final lastFix = _lastLocationAt;
    final fixAgeS = lastFix == null
        ? 999999
        : now.difference(lastFix).inSeconds;
    final moving = _gpsSpeed > 4 && fixAgeS <= 12;

    if (moving) {
      _stationarySince = null;
      if (!ride.riding) unawaited(_startRide());
      return;
    }

    // GPS updates can stop while parked (distance filter). Decay stale speed so
    // a finished ride can be detected and saved.
    if (fixAgeS > 12 && _gpsSpeed != 0) _gpsSpeed = 0;

    if (ride.riding) {
      _stationarySince ??= lastFix ?? now;
      if (now.difference(_stationarySince!).inSeconds > 120) {
        unawaited(_finishRide());
      }
    }
  }

  DateTime? _stationarySince;

  Future<void> _finishRide() async {
    if (_serviceOwnsRides) return;
    if (!ride.riding && !_tracker.riding) return;
    final stoppedAt = DateTime.now();
    final parkedPoint = _tracker.lastPoint;
    final durationS = ride.durationS;
    final distanceM = ride.distanceM;
    final finished = await _tracker.stop(
      socEnd: _battery.soc,
      endPlace: parkedPoint == null ? null : 'Parked',
    );
    _stationarySince = null;
    if (finished != null) {
      _realRides = [finished, ..._realRides];
      await _storage.setRides(_realRides);
      _log('Ride saved · ${Fmt.distance(finished.distanceM)}');
    } else {
      _log(
        'Ride not saved · ${Fmt.distance(distanceM)} · ${Fmt.duration(durationS)} (needs 250 m and 60 s)',
      );
    }
    if (parkedPoint != null) {
      await setParkedSpot(
        ParkedSpot(
          lat: parkedPoint.lat,
          lng: parkedPoint.lng,
          accuracyM: _tracker.lastAccuracy,
          time: stoppedAt,
          place: 'Parked',
        ),
      );
    }
  }

  void _estimateRealRange() {
    _range = estimateRange(_battery, efficiency, mode: reportedRideMode);
  }

  static RideMode? _storedRideMode(String? raw) {
    for (final mode in RideMode.values) {
      if (mode.name == raw) return mode;
    }
    return null;
  }

  // ---------------------------------------------------------------- BLE callbacks

  void _onLink(
    LinkPhase phase, {
    bool reconnecting = false,
    String? error,
    String? deviceName,
  }) {
    final was = _linkPhase;
    _linkPhase = phase;
    _reconnecting = reconnecting;
    _linkError = error;
    _deviceName = deviceName ?? _deviceName;
    _linkLive =
        phase == LinkPhase.ready &&
        _lastTelemetryAt != null &&
        DateTime.now().difference(_lastTelemetryAt!) <= telemetryStaleAfter;
    if (phase == LinkPhase.ready && was != LinkPhase.ready) {
      _sweepToken++;
      _stationarySince = null;
      if (!_serviceOwnsRides && _appInForeground && locationReady) {
        unawaited(_tracker.startMonitoring());
      }
      unawaited(_pushCuesToService());
    }
    if (phase == LinkPhase.idle) {
      _gpsSpeed = 0;
      if (!_serviceOwnsRides) {
        if (ride.riding) unawaited(_finishRide());
        _tracker.stopMonitoring();
      }
    }
    notifyListeners();
  }

  void _onStats(int tag, List<int> bytes) {
    _stats[tag] = StatsSnapshot(
      tag: tag,
      bytes: bytes,
      updatedAt: DateTime.now(),
      summary: VidaStatsTags.summary(tag, bytes),
    );
  }

  void _onBattery(BatterySnapshot battery) {
    // A single status nibble is not enough to claim the charger is connected.
    // Confirm it over two BMS frames; the SOC trend catches slow charging even
    // when the status nibble never changes.
    _chargingFrames = battery.charging ? _chargingFrames + 1 : 0;
    if (_chargingFrames >= 2) {
      _rawCharging = true;
    } else if (!battery.charging) {
      _rawCharging = false;
    }
    final shown = battery.copyWith(fresh: true, charging: _rawCharging);
    _battery = shown;
    _lastTelemetryAt = DateTime.now();
    _linkLive = true;
    _trackChargingFromBattery(shown);
    _estimateRealRange();
    if (battery.charging && ride.charging == null && !ride.riding) {
      _realRide = ride.copyWith(
        charging: ChargingLive(
          start: DateTime.now(),
          socStart: battery.soc ?? 0,
          socEnd: battery.soc ?? 0,
          durationS: 0,
          percentPerHour: 0,
        ),
      );
    }
    notifyListeners();
  }

  void _trackChargingFromBattery(BatterySnapshot battery) {
    final soc = battery.total.soc;
    if (soc == null) return;
    final now = DateTime.now();
    _socHistory.add((at: now, soc: soc));
    while (_socHistory.isNotEmpty &&
        now.difference(_socHistory.first.at) > const Duration(seconds: 30)) {
      _socHistory.removeAt(0);
    }
    if (ride.riding || _gpsSpeed > 4) {
      _chargingByTrend = false;
      return;
    }
    if (_socHistory.length < 3) return;
    final first = _socHistory.first;
    final span = now.difference(first.at).inSeconds;
    if (span < 8) return;
    final change = soc - first.soc;
    if (change >= 0.05) {
      _chargingByTrend = true;
    } else if (change <= -0.05) {
      _chargingByTrend = false;
    }
  }

  void _onVehicle(VehicleStatus status) {
    final odometer = status.odometerKm ?? _vehicle.odometerKm;
    _vehicle = status.copyWith(odometerKm: odometer);
    _lastTelemetryAt = DateTime.now();
    _linkLive = true;
    _tracker.setMode(reportedRideMode);
    _estimateRealRange();
    notifyListeners();
  }

  DateTime? _lastGpsNotify;

  /// GPS fixes received while monitoring but before a ride starts. These only
  /// need to wake state when movement begins; raw fixes arrive too often to
  /// rebuild the whole app for each one.
  void _onLocationFix(GeoPoint point, double speedKmh) {
    if (!_appInForeground) return;
    _gpsSpeed = speedKmh;
    _lastLocation = point;
    _lastLocationAt = DateTime.now();
    if (!_serviceOwnsRides && connected && !ride.riding && speedKmh > 4) {
      unawaited(_startRide());
      return;
    }
    final now = DateTime.now();
    if (_lastGpsNotify != null &&
        now.difference(_lastGpsNotify!).inSeconds < 1) {
      return;
    }
    _lastGpsNotify = now;
    notifyListeners();
  }

  /// Fixes inside a ride. RideTracker emits the live RideState separately, so
  /// notifying here would double every rebuild.
  void _onGpsPoint(GeoPoint point, double speedKmh) {
    if (!_appInForeground) return;
    _gpsSpeed = speedKmh;
    _lastLocation = point;
    _lastLocationAt = DateTime.now();
  }

  bool _rideStarting = false;

  Future<void> _startRide() async {
    if (_serviceOwnsRides ||
        !_appInForeground ||
        _rideStarting ||
        !connected ||
        ride.riding ||
        _tracker.riding) {
      return;
    }
    _rideStarting = true;
    try {
      await _tracker.start(
        socStart: _battery.soc ?? 0,
        place: _parkedSpot?.place ?? 'Start',
        mode: rideMode,
      );
      if (_tracker.riding) _log('Ride recording started');
    } finally {
      _rideStarting = false;
    }
  }

  void _onPhoneEvent(PhoneEvent event) {
    final label = switch (event.kind) {
      PhoneEventKind.navigation =>
        event.active ? 'navigation' : 'navigation ended',
      PhoneEventKind.media =>
        event.active
            ? 'media ${event.playing ? 'playing' : 'paused'}'
            : 'media ended',
      PhoneEventKind.call => 'call ${event.active ? event.phase : 'ended'}',
    };
    _lastPhoneEvent = label;
    _lastPhoneEventAt = DateTime.now();
    _appendFrame(
      BleFrame(
        at: _lastPhoneEventAt!,
        direction: BleFrameDirection.event,
        label: 'Phone cue · $label',
      ),
    );
    switch (event.kind) {
      case PhoneEventKind.navigation:
        final preview = event.preview;
        if (preview != null) _onNavPreview(preview);
      case PhoneEventKind.media:
        _onMediaEvent(event);
      case PhoneEventKind.call:
        _onCallEvent(event);
    }
  }

  void _onNavPreview(NavPreview preview) {
    final enabled = connected && isEnabled(Feature.directions);
    final mirror = enabled && preview.active;
    final shown = preview.copyWith(onScooter: mirror);
    // An inactive preview is the "navigation ended" frame. It must still be
    // written when a previous preview had been mirrored, otherwise the cluster
    // keeps showing the last turn forever.
    final wasOnScooter = _nav.active && _nav.onScooter;
    _nav = shown;
    if (mirror || (wasOnScooter && connected)) unawaited(_sendNav(shown));
    notifyListeners();
  }

  void _onMediaEvent(PhoneEvent event) {
    final media = NavBridge.parseMedia(event);
    _media = media.onScooter ? media : null;
    if (connected) {
      if (isEnabled(Feature.music) && !_call.inCall) {
        unawaited(_sendMusic(_media));
      } else {
        unawaited(_sendMusic(null));
      }
    }
    notifyListeners();
  }

  void _onCallEvent(PhoneEvent event) {
    final call = NavBridge.parseCall(event);
    _call = call;
    if (connected && isEnabled(Feature.calls)) {
      unawaited(_setCallState(call));
    }
    if (!call.inCall && connected && isEnabled(Feature.music)) {
      unawaited(_sendMusic(_media));
    }
    notifyListeners();
  }

  void _onHandlebar(String action) {
    _log('Handlebar · $action');
    switch (action) {
      case 'play_pause':
        _togglePlayPause();
      case 'next':
        _mediaAction('next');
      case 'previous':
        _mediaAction('previous');
      case 'answer':
        answerCall();
      case 'reject':
        declineCall();
    }
  }

  // ---------------------------------------------------------------- public actions

  Future<void> completeOnboarding() async {
    _onboardingDone = true;
    await _storage.setOnboardingDone(true);
    notifyListeners();
  }

  void replayOnboarding() {
    _onboardingDone = false;
    _storage.setOnboardingDone(false);
    notifyListeners();
  }

  Future<void> scan() => _ble.startScan();
  Future<void> stopScan() => _ble.stopScan();
  Stream<List<DiscoveredScooter>> get scanResults => _ble.scanResults;
  Future<bool> ensureBluetooth() => _ble.ensureAdapter();

  Future<bool> pairScooter({
    required DiscoveredScooter found,
    required String nickname,
    String? pin,
  }) {
    return _connectAndSave(
      device: found.device,
      bleName: found.name,
      nickname: nickname,
      pin: pin,
    );
  }

  /// Pairs a scooter by its Bluetooth address (MAC on Android, UUID on iOS)
  /// when it cannot be found by scanning.
  Future<bool> pairManualAddress({
    required String address,
    required String nickname,
    String? pin,
  }) async {
    final id = normalizeBluetoothAddress(address);
    if (id == null) return false;
    final name = nickname.trim().isEmpty ? 'HMC' : nickname.trim();
    return _connectAndSave(
      device: BluetoothDevice.fromId(id),
      bleName: name,
      nickname: nickname,
      pin: pin,
    );
  }

  Future<bool> _connectAndSave({
    required BluetoothDevice device,
    required String bleName,
    required String nickname,
    String? pin,
  }) async {
    _userDisconnected = false;
    _linkPhase = LinkPhase.connecting;
    _deviceName = bleName;
    notifyListeners();
    // Connect in-app once to complete pairing/bonding, then hand the link to
    // the Android foreground service so it survives the app going background.
    final ok = await _ble.connect(
      device,
      pin: pin,
      name: bleName,
      autoConnect: false,
    );
    if (!ok) {
      _linkPhase = LinkPhase.idle;
      notifyListeners();
      return false;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _ble.disconnect(userInitiated: true, quiet: true);
      await _pushCuesToService(force: true);
      final started = await _fg.start(
        deviceId: device.remoteId.str,
        name: bleName,
        pin: pin,
        place: _parkedSpot?.place ?? 'Start',
      );
      if (started) {
        _serviceOwnsRides = true;
      } else {
        _log('Foreground BLE service unavailable · using in-app link');
        final fallback = await _ble.connect(
          device,
          pin: pin,
          name: bleName,
          autoConnect: isEnabled(Feature.autoConnect),
        );
        if (!fallback) {
          _linkPhase = LinkPhase.idle;
          notifyListeners();
          return false;
        }
      }
    }
    final scooter = SavedScooter(
      id: device.remoteId.str,
      name: nickname.trim().isEmpty ? 'My scooter' : nickname.trim(),
      bleName: bleName,
      pin: pin,
      lastUsed: DateTime.now(),
    );
    _scooters = [scooter, ..._scooters.where((s) => s.id != scooter.id)];
    _activeScooterId = scooter.id;
    await _storage.setScooters(_scooters);
    await _storage.setActiveScooterId(scooter.id);
    _onboardingDone = true;
    await _storage.setOnboardingDone(true);
    notifyListeners();
    return true;
  }

  Future<void> connectActive() async {
    final scooter = activeScooter;
    if (scooter == null || _linkPhase != LinkPhase.idle) return;
    _userDisconnected = false;
    _linkPhase = LinkPhase.connecting;
    _linkError = null;
    notifyListeners();
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _pushCuesToService(force: true);
      final started = await _fg.start(
        deviceId: scooter.id,
        name: scooter.bleName,
        pin: scooter.pin,
        place: _parkedSpot?.place ?? 'Start',
      );
      if (started) {
        _serviceOwnsRides = true;
        _scooters = [
          for (final s in _scooters)
            s.id == scooter.id ? s.copyWith(lastUsed: DateTime.now()) : s,
        ];
        await _storage.setScooters(_scooters);
        notifyListeners();
        return;
      }
      _log('Foreground BLE service unavailable · using in-app link');
    }
    final ok = await _ble.connect(
      BluetoothDevice.fromId(scooter.id),
      pin: scooter.pin,
      name: scooter.bleName,
      autoConnect: isEnabled(Feature.autoConnect),
    );
    if (!ok) {
      _linkPhase = LinkPhase.idle;
    } else {
      _scooters = [
        for (final s in _scooters)
          s.id == scooter.id ? s.copyWith(lastUsed: DateTime.now()) : s,
      ];
      await _storage.setScooters(_scooters);
    }
    notifyListeners();
  }

  Future<void> disconnect() async {
    _userDisconnected = true;
    await _fg.stop();
    _serviceOwnsRides = false;
    await _ble.disconnect(userInitiated: true);
    _linkPhase = LinkPhase.idle;
    _linkLive = false;
    _gpsSpeed = 0;
    await _reloadPersisted();
    notifyListeners();
  }

  // ---------------------------------------------------------------- diagnostics

  /// Actions the communication-log screen can run to generate traffic.
  Future<void> collectDiagnostics() async {
    if (!_captureFrames) setFrameCapture(true);
    _log('Collecting diagnostics…');
    if (_serviceOwnsRides) {
      await _fg.readInfo();
      await _fg.write('0103', const [0, 1]);
      await _fg.requestStats();
    } else {
      await _ble.readInfo();
      await _ble.sendHeartbeat();
      await _ble.requestStats();
    }
    _log('Diagnostics collection finished');
  }

  Future<void> readTcuInfo() =>
      _serviceOwnsRides ? _fg.readInfo() : _ble.readInfo();
  Future<void> requestStats() =>
      _serviceOwnsRides ? _fg.requestStats() : _ble.requestStats();
  Future<void> sendHeartbeat() => _serviceOwnsRides
      ? _fg.write('0103', const [0, 1])
      : _ble.sendHeartbeat();

  Future<void> sendTestCall() async {
    if (!_serviceOwnsRides) return _ble.sendTestCall();
    await _fg.write('0302', vidaCaller('Test call'));
    await _fg.write(
      '0301',
      vidaPhoneStatus(now: DateTime.now(), call: CallPhase.ringing),
    );
    _log('Test call sent to the cluster');
    unawaited(
      Future<void>.delayed(const Duration(seconds: 6), () async {
        await _fg.write('0302', vidaCaller(''));
        await _fg.write('0301', vidaPhoneStatus(now: DateTime.now()));
      }),
    );
  }

  Future<void> sendTestNavigation() async {
    if (!_serviceOwnsRides) return _ble.sendTestNavigation();
    await _fg.write(
      '0303',
      vidaNavFrame(
        const NavPreview(
          active: true,
          maneuver: Maneuver.right,
          distanceM: 200,
          road: 'Test road',
        ),
      ),
    );
    _log('Test navigation sent to the cluster');
  }

  Future<void> sendTestMusic() async {
    if (!_serviceOwnsRides) return _ble.sendTestMusic();
    await _fg.write('0305', vidaSong('Test song', 'MyScooty'));
    await _fg.write('0304', vidaMusicState(playing: true, progressPercent: 10));
    _log('Test song sent to the cluster');
  }

  void clearTestCues() {
    if (!_serviceOwnsRides) {
      _ble.clearTestCues();
      return;
    }
    unawaited(() async {
      await _fg.write('0302', vidaCaller(''));
      await _fg.write('0301', vidaPhoneStatus(now: DateTime.now()));
      await _fg.write('0303', vidaNavFrame(const NavPreview(active: false)));
      await _fg.write('0305', List<int>.filled(28, 0));
      await _fg.write(
        '0304',
        vidaMusicState(playing: false, sessionActive: false),
      );
      _log('Cluster cues cleared');
    }());
  }

  Future<void> selectScooter(String id) async {
    if (_activeScooterId == id) return;
    await disconnect();
    _activeScooterId = id;
    await _storage.setActiveScooterId(id);
    notifyListeners();
    await connectActive();
  }

  Future<void> renameScooter(String id, String name) async {
    _scooters = _scooters
        .map((s) => s.id == id ? s.copyWith(name: name) : s)
        .toList();
    await _storage.setScooters(_scooters);
    notifyListeners();
  }

  Future<void> removeScooter(String id) async {
    _scooters = _scooters.where((s) => s.id != id).toList();
    if (_activeScooterId == id) {
      _activeScooterId = _scooters.isEmpty ? null : _scooters.first.id;
    }
    await _storage.setScooters(_scooters);
    await _storage.setActiveScooterId(_activeScooterId);
    notifyListeners();
  }

  Future<void> addScooter(SavedScooter scooter) async {
    _scooters = [scooter, ..._scooters.where((s) => s.id != scooter.id)];
    _activeScooterId = scooter.id;
    await _storage.setScooters(_scooters);
    await _storage.setActiveScooterId(scooter.id);
    notifyListeners();
  }

  Future<void> setFeature(Feature feature, bool on) async {
    if (on) {
      _disabledFeatures.remove(feature);
    } else {
      _disabledFeatures.add(feature);
    }
    await _storage.setDisabledFeatures(_disabledFeatures);
    // Apply the change to the cluster immediately, not at the next cue.
    switch (feature) {
      case Feature.directions:
        unawaited(_sendNav(on ? _nav : const NavPreview(active: false)));
        break;
      case Feature.music:
        unawaited(_sendMusic(on ? _media : null));
        break;
      case Feature.calls:
        unawaited(_setCallState(on ? _call : const CallState()));
        break;
      case Feature.handlebar:
      case Feature.autoConnect:
        break;
    }
    notifyListeners();
  }

  Future<void> setAlert(AppAlert alert, bool on) async {
    if (on) {
      _disabledAlerts.remove(alert);
    } else {
      _disabledAlerts.add(alert);
    }
    await _storage.setDisabledAlerts(_disabledAlerts);
    notifyListeners();
  }

  Future<void> setDisplaySetupDone(bool done) async {
    _displaySetupDone = done;
    await _storage.setDisplaySetupDone(done);
    notifyListeners();
  }

  Future<void> setChargeTarget(int value) async {
    _chargeTarget = value;
    await _storage.setChargeTarget(value);
    notifyListeners();
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    _themeMode = mode;
    await _storage.setThemeMode(mode);
    notifyListeners();
  }

  Future<void> setAccentTheme(AccentTheme accent) async {
    _accentTheme = accent;
    await _storage.setAccentTheme(accent);
    notifyListeners();
  }

  Future<void> setUseGradients(bool value) async {
    _useGradients = value;
    await _storage.setGradients(value);
    notifyListeners();
  }

  Future<void> setRideMode(RideMode? mode) async {
    _rideModeOverride = mode;
    await _storage.setRideModeOverride(mode?.name);
    _estimateRealRange();
    notifyListeners();
  }

  Future<void> calibrateOdometer(double km) async {
    final now = DateTime.now();
    _odometerBaseKm = km;
    _odometerBaseAt = now.millisecondsSinceEpoch;
    await _storage.setOdometerBase(km, now);
    notifyListeners();
  }

  Future<void> setParkedSpot(ParkedSpot? spot) async {
    _parkedSpot = spot;
    await _storage.setParkedSpot(spot);
    notifyListeners();
  }

  Future<void> deleteRide(String id) async {
    _realRides = _realRides.where((r) => r.id != id).toList();
    await _storage.setRides(_realRides);
    notifyListeners();
  }

  Future<void> clearRides() async {
    _realRides = [];
    await _storage.setRides(_realRides);
    notifyListeners();
  }

  /// Portable backup of rides, charging history, parked spot and settings.
  /// Bluetooth PINs stay on this device.
  String exportBackupJson() => _storage.exportBackupJson();

  /// Replaces local data with a backup. Callers ask for confirmation first.
  Future<void> restoreBackup(String text) async {
    await _storage.importBackupJson(text);
    _loadPersisted();
    _estimateRealRange();
    _log('Backup restored · ${_realRides.length} rides');
    notifyListeners();
  }

  Future<void> stopRideNow() async {
    if (_serviceOwnsRides) {
      if (ride.riding) await _fg.stopRide();
      return;
    }
    if (ride.riding) await _finishRide();
  }

  // ---------------------------------------------------------------- media / calls

  void _togglePlayPause() {
    final media = _media;
    if (media == null) return;
    _media = media.copyWith(playing: !media.playing);
    if (connected && isEnabled(Feature.music)) unawaited(_sendMusic(_media));
    notifyListeners();
  }

  void _mediaAction(String action) {
    if (action == 'play_pause') _togglePlayPause();
  }

  void mediaAction(String action) => _mediaAction(action);

  void answerCall() {
    if (!_call.inCall) return;
    _call = CallState(
      phase: CallPhase.active,
      name: _call.name,
      connectedAt: DateTime.now(),
      onScooter: true,
    );
    notifyListeners();
  }

  void declineCall() {
    if (!_call.inCall) return;
    _call = CallState(
      phase: CallPhase.ended,
      name: _call.name,
      onScooter: true,
    );
    notifyListeners();
  }

  void endCall() {
    if (!_call.inCall) return;
    _call = CallState(
      phase: CallPhase.ended,
      name: _call.name,
      connectedAt: _call.connectedAt,
      onScooter: true,
    );
    notifyListeners();
  }

  // ---------------------------------------------------------------- permissions

  String get locationMessage => switch (_locationSetup) {
    LocationSetup.checking => 'Checking location access',
    LocationSetup.ready => 'Location ready for ride recording',
    LocationSetup.permissionOff =>
      'Allow location access to record rides and parking',
    LocationSetup.serviceOff =>
      'Turn on phone location to record rides and parking',
  };

  Future<void> _prepareLocation({required bool requestPermission}) async {
    try {
      var status = await Permission.locationWhenInUse.status;
      if (status == PermissionStatus.denied && requestPermission) {
        status = await Permission.locationWhenInUse.request();
      }
      if (status != PermissionStatus.granted) {
        _setLocationSetup(LocationSetup.permissionOff);
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        _setLocationSetup(LocationSetup.serviceOff);
        return;
      }
      _setLocationSetup(LocationSetup.ready);
      if (_appInForeground && connected && !_serviceOwnsRides) {
        unawaited(_tracker.startMonitoring());
      }
    } catch (error) {
      _log('Location unavailable: $error');
      _setLocationSetup(LocationSetup.permissionOff);
    }
  }

  void _setLocationSetup(LocationSetup setup) {
    if (_locationSetup == setup) return;
    _locationSetup = setup;
    notifyListeners();
  }

  /// Opens the most useful system screen for the current location problem.
  Future<void> fixLocation() async {
    switch (_locationSetup) {
      case LocationSetup.permissionOff:
        await Geolocator.openAppSettings();
      case LocationSetup.serviceOff:
        await Geolocator.openLocationSettings();
      case LocationSetup.checking:
      case LocationSetup.ready:
        await _prepareLocation(requestPermission: true);
    }
  }

  Future<void> requestLocationPermission() =>
      _prepareLocation(requestPermission: true);

  bool get notificationAccess => _navBridge.listenerConnected;
  Future<bool> checkNotificationAccess() async {
    final result = await _navBridge.hasNotificationAccess();
    notifyListeners();
    return result;
  }

  Future<void> openNotificationAccessSettings() =>
      _navBridge.openNotificationAccessSettings();

  Future<void> refreshNotificationAccess() async {
    await _navBridge.hasNotificationAccess();
    notifyListeners();
  }

  // ---------------------------------------------------------------- lifecycle

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _phoneSub?.cancel();
    _ble.dispose();
    _tracker.dispose();
    super.dispose();
  }
}
