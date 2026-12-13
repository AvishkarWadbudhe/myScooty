import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../logic/ble_address.dart';
import '../logic/ride_math.dart';
import '../models/models.dart';
import '../services/nav_bridge.dart';
import '../services/ride_tracker.dart';
import '../services/storage.dart';
import '../services/vida_ble_service.dart';

/// The single app-wide state object. Screens read values from here and call
/// actions here.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState._(this._storage);

  final Storage _storage;
  late final VidaBleService _ble;
  late final RideTracker _tracker;
  final NavBridge _navBridge = NavBridge();
  Timer? _timer;
  StreamSubscription<NavPreview>? _navSub;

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

  AccentTheme _accentTheme = AccentTheme.ember;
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
  bool get connected => _linkPhase == LinkPhase.ready;
  bool get linked => connected;

  /// True when the rider pressed Disconnect in this session; auto-connect
  /// respects that until the app is opened again.
  bool _userDisconnected = false;

  int _sweepToken = 0;
  int get sweepToken => _sweepToken;

  final List<String> _logLines = [];
  List<String> get logLines => List.unmodifiable(_logLines);
  Map<String, String> _tcuInfo = {};
  Map<String, String> get tcuInfo => Map.unmodifiable(_tcuInfo);

  // ---------------------------------------------------------------- shown telemetry

  BatterySnapshot _battery = const BatterySnapshot();
  BatterySnapshot get battery => _battery;

  VehicleStatus _vehicle = const VehicleStatus();
  VehicleStatus get vehicle => _vehicle;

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

  DateTime _now = DateTime.now();
  DateTime get now => _now;

  DriveState get driveState => DriveState.of(
    _battery.total.status,
    _battery.charging || (ride.charging != null),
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
  List<TelemetryPoint> get telemetry => const [];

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

  Future<void> _init() async {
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

    _ble = VidaBleService(
      onLink: _onLink,
      onBattery: _onBattery,
      onVehicle: _onVehicle,
      onLog: _log,
      onInfo: (info) {
        _tcuInfo = info;
        notifyListeners();
      },
      onButton: _onHandlebar,
    );
    _tracker = RideTracker(
      onPoint: _onGpsPoint,
      onState: (state) {
        _realRide = state;
        notifyListeners();
      },
      onError: _log,
    );
    _navSub = _navBridge.previews.listen(_onNavPreview);
    unawaited(refreshNotificationAccess());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addObserver(this);
    // Let the first frame land so any Bluetooth permission prompt has a window.
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoConnectOnOpen());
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      // The app is closing: drop the GATT link so the TCU can advertise again.
      _ble.disconnect(userInitiated: true, quiet: true);
    } else if (state == AppLifecycleState.resumed) {
      // A link may have been dropped while we were away, and the rider may
      // have just granted notification access in system settings.
      _autoConnectOnOpen();
      unawaited(refreshNotificationAccess());
    }
  }

  void _log(String line) {
    final stamp = DateTime.now();
    final text =
        '${stamp.hour.toString().padLeft(2, '0')}:${stamp.minute.toString().padLeft(2, '0')}:${stamp.second.toString().padLeft(2, '0')}  $line';
    _logLines.add(text);
    if (_logLines.length > 200) _logLines.removeAt(0);
    notifyListeners();
  }

  // ---------------------------------------------------------------- ticking

  void _tick() {
    final now = DateTime.now();
    _now = now;
    if (ride.riding) {
      _realRide = ride.copyWith(
        durationS: ride.startedAt == null
            ? ride.durationS
            : now.difference(ride.startedAt!).inSeconds,
      );
    }
    _maybeRecordRide(now);
    _estimateRealRange();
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
    if (!connected) return;
    final moving = _gpsSpeed > 4;
    if (moving) {
      _stationarySince = null;
      if (!ride.riding) {
        _log('Ride recording started');
        _tracker.start(socStart: _battery.soc ?? 0, place: 'Start');
      }
    } else if (ride.riding) {
      _stationarySince ??= now;
      if (now.difference(_stationarySince!).inSeconds > 120) {
        _finishRide();
      }
    }
  }

  DateTime? _stationarySince;

  Future<void> _finishRide() async {
    final finished = await _tracker.stop(socEnd: _battery.soc);
    _stationarySince = null;
    if (finished != null) {
      _realRides = [finished, ..._realRides];
      await _storage.setRides(_realRides);
      _log('Ride saved · ${Fmt.distance(finished.distanceM)}');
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
    _linkLive = phase == LinkPhase.ready;
    if (phase == LinkPhase.ready && was != LinkPhase.ready) {
      _sweepToken++;
      _stationarySince = null;
    }
    if (phase == LinkPhase.idle) {
      _gpsSpeed = 0;
    }
    notifyListeners();
  }

  void _onBattery(BatterySnapshot battery) {
    _battery = battery.copyWith(fresh: true);
    _linkLive = true;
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

  void _onVehicle(VehicleStatus status) {
    final odometer = status.odometerKm ?? _vehicle.odometerKm;
    _vehicle = status.copyWith(odometerKm: odometer);
    _estimateRealRange();
    notifyListeners();
  }

  void _onGpsPoint(GeoPoint point, double speedKmh) {
    _gpsSpeed = speedKmh;
    notifyListeners();
  }

  void _onNavPreview(NavPreview preview) {
    final shown = preview.copyWith(onScooter: connected && preview.active);
    _nav = shown;
    if (connected) _ble.sendNav(shown);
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
    final ok = await _ble.connect(
      device,
      pin: pin,
      name: bleName,
      autoConnect: isEnabled(Feature.autoConnect),
    );
    if (!ok) {
      _linkPhase = LinkPhase.idle;
      notifyListeners();
      return false;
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
    await _ble.disconnect(userInitiated: true);
    _linkPhase = LinkPhase.idle;
    _linkLive = false;
    _gpsSpeed = 0;
    notifyListeners();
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

  Future<void> stopRideNow() async {
    if (ride.riding) await _finishRide();
  }

  // ---------------------------------------------------------------- media / calls

  void _togglePlayPause() {
    final media = _media;
    if (media == null) return;
    _media = media.copyWith(playing: !media.playing);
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
    _navSub?.cancel();
    _ble.dispose();
    _tracker.dispose();
    super.dispose();
  }
}
