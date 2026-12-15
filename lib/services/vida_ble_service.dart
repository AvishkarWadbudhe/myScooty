import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/models.dart';
import 'vida_protocol.dart';

class DiscoveredScooter {
  const DiscoveredScooter({
    required this.device,
    required this.name,
    required this.rssi,
    required this.vida,
    this.bonded = false,
    this.connected = false,
    this.advertising = true,
  });

  final BluetoothDevice device;
  final String name;

  /// Signal strength from the last advertisement; null when the scooter is
  /// only known from the phone's paired/connected list.
  final int? rssi;
  final bool vida;

  /// Paired with this phone in Android's Bluetooth settings.
  final bool bonded;

  /// Currently GATT-connected on this phone, possibly by another app.
  final bool connected;

  /// Heard advertising during the current scan.
  final bool advertising;

  String get id => device.remoteId.str;
}

/// The real Bluetooth link to a Hero Vida TCU. Only plaintext services are used.
/// All callbacks fire on the main isolate.
class VidaBleService {
  VidaBleService({
    required this.onLink,
    required this.onBattery,
    required this.onVehicle,
    required this.onLog,
    required this.onInfo,
    this.onFrame,
    this.onStats,
    this.onButton,
  });

  final void Function(
    LinkPhase phase, {
    bool reconnecting,
    String? error,
    String? deviceName,
  })
  onLink;
  final void Function(BatterySnapshot battery) onBattery;
  final void Function(VehicleStatus status) onVehicle;
  final void Function(String line) onLog;
  final void Function(Map<String, String> info) onInfo;

  /// Every GATT frame read, written or notified, plus subscribe milestones.
  /// Raw bytes are copied so callers can keep them after the BLE callback ends.
  final void Function(BleFrame frame)? onFrame;

  /// Latest raw frame for each stats tag, including decoded BMS tag 1.
  final void Function(int tag, List<int> bytes)? onStats;
  final void Function(String action)? onButton;

  final _scanController = StreamController<List<DiscoveredScooter>>.broadcast();
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connectionSub;

  /// Devices that are paired or already connected, so they still show when the
  /// TCU is not advertising (a connected scooter stops advertising).
  final Map<String, DiscoveredScooter> _knownDevices = {};
  final Set<String> _bondedIds = {};
  Map<String, DiscoveredScooter> _advertised = {};
  final Map<Guid, BluetoothCharacteristic> _characteristics = {};
  final List<StreamSubscription<List<int>>> _valueSubs = [];
  BluetoothDevice? _device;
  Timer? _phoneTimer;
  Timer? _heartbeatWatchdog;
  Timer? _reconnectTimer;
  Timer? _testCueTimer;
  Timer? _statsProbeTimer;
  Timer? _mediaRefreshTimer;
  final List<Timer> _statsProbeSteps = [];
  final Set<int> _seenStatsTags = {};
  bool _ready = false;
  bool _disconnectingByUser = false;
  String? _deviceName;
  DateTime? _lastButtonAt;
  List<int>? _lastButtonFrame;
  Future<void> _writeChain = Future.value();
  String? _pin;
  bool _autoConnect = true;

  // Phone cues for the cluster.
  CallPhase _call = CallPhase.idle;
  DateTime? _callStartedAt;
  int _callDurationS = 0;
  MediaState? _activeMedia;
  int _batteryBars = 3;
  int _signal = 4;
  int _unread = 0;
  int _missed = 0;

  Stream<List<DiscoveredScooter>> get scanResults => _scanController.stream;
  bool get isBusy => _ready;
  bool get scanning => FlutterBluePlus.isScanningNow;

  void _frame(
    BleFrameDirection direction,
    Guid uuid,
    List<int> bytes, {
    String detail = '',
    bool isError = false,
  }) {
    onFrame?.call(
      BleFrame(
        at: DateTime.now(),
        direction: direction,
        label: VidaUuids.label(uuid),
        bytes: List<int>.from(bytes),
        detail: detail,
        isError: isError,
      ),
    );
  }

  void _event(String label, {bool isError = false}) {
    onFrame?.call(
      BleFrame(
        at: DateTime.now(),
        direction: BleFrameDirection.event,
        label: label,
        isError: isError,
      ),
    );
  }

  /// The info frame carries the IMEI in bytes 0–14 and VIN in 15–31. Those are
  /// never written to the log, even in raw-frame mode.
  List<int> _redactInfo(List<int> bytes) {
    final copy = List<int>.from(bytes);
    for (var i = 0; i < copy.length && i < 32; i++) {
      copy[i] = 0;
    }
    return copy;
  }

  Future<bool> ensureAdapter() async {
    try {
      if (await FlutterBluePlus.isSupported == false) {
        onLog('Bluetooth LE is not available on this device');
        return false;
      }
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        await FlutterBluePlus.turnOn();
      }
      return FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on;
    } catch (error) {
      onLog('Bluetooth unavailable: $error');
      return false;
    }
  }

  Future<void> startScan({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    await stopScan();
    _advertised = {};
    if (!await ensureAdapter()) {
      onLink(LinkPhase.idle, error: 'Bluetooth is off');
      return;
    }
    await _loadKnownDevices();
    try {
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        final seen = <String, DiscoveredScooter>{};
        for (final result in results) {
          final name = result.advertisementData.advName.isNotEmpty
              ? result.advertisementData.advName
              : result.device.platformName;
          final services = result.advertisementData.serviceUuids
              .map((g) => g.str.toLowerCase())
              .toSet();
          if (!_isVida(name, services)) continue;
          final id = result.device.remoteId.str;
          seen[id] = DiscoveredScooter(
            device: result.device,
            name: name.isEmpty ? 'Vida scooter' : name,
            rssi: result.rssi,
            vida: true,
            bonded: _bondedIds.contains(id),
          );
        }
        _advertised = seen;
        _publishScan(_mergedDevices());
      });
      await FlutterBluePlus.startScan(
        timeout: timeout,
        continuousUpdates: true,
        removeIfGone: const Duration(seconds: 12),
        // The manifest declares BLUETOOTH_SCAN as neverForLocation, so Android
        // 12+ does not need location permission or the location toggle.
        androidUsesFineLocation: false,
      );
      // The scan request grants Bluetooth permissions, so the paired and
      // connected lists can be read again now.
      await _loadKnownDevices();
      _publishScan(_mergedDevices());
      onLog('Scanning for Vida scooters');
    } catch (error) {
      onLog('Scan failed: $error');
      final message = error.toString().contains('Location services')
          ? 'Turn on Location services, then scan again'
          : 'Scan failed — allow Nearby devices';
      onLink(LinkPhase.idle, error: message);
    }
  }

  /// A Hero TCU advertises as `HMC_<digits>` or includes one of its services.
  static bool _isVida(String name, Set<String> services) =>
      name.trim().toLowerCase().startsWith('hmc_') ||
      services.contains(VidaUuids.serviceInfo.str.toLowerCase()) ||
      services.contains(VidaUuids.serviceStats.str.toLowerCase());

  /// Scooters in the phone's paired list, or connected to the phone (including
  /// by the official app), do not advertise and would otherwise be missing.
  Future<void> _loadKnownDevices() async {
    _knownDevices.clear();
    _bondedIds.clear();
    try {
      for (final device in await FlutterBluePlus.bondedDevices) {
        final name = device.platformName;
        if (!_isVida(name, const {})) continue;
        _bondedIds.add(device.remoteId.str);
        _knownDevices[device.remoteId.str] = DiscoveredScooter(
          device: device,
          name: name.isEmpty ? 'Vida scooter' : name,
          rssi: null,
          vida: true,
          bonded: true,
          advertising: false,
        );
      }
    } catch (error) {
      onLog('Paired devices unavailable: $error');
    }
    try {
      final devices = await FlutterBluePlus.systemDevices([
        VidaUuids.serviceInfo,
        VidaUuids.serviceStats,
      ]);
      for (final device in devices) {
        final id = device.remoteId.str;
        final existing = _knownDevices[id];
        final name = device.platformName.isNotEmpty
            ? device.platformName
            : existing?.name ?? '';
        // Active GATT links are shown even without the Vida name prefix: this
        // is where a scooter held by another app shows up.
        if (existing == null && name.isEmpty) continue;
        _knownDevices[id] = DiscoveredScooter(
          device: device,
          name: name.isEmpty ? 'Vida scooter' : name,
          rssi: existing?.rssi,
          vida: true,
          bonded: _bondedIds.contains(id) || (existing?.bonded ?? false),
          connected: true,
          advertising: false,
        );
      }
    } catch (error) {
      onLog('Connected devices unavailable: $error');
    }
  }

  List<DiscoveredScooter> _mergedDevices() {
    final merged = <String, DiscoveredScooter>{};
    for (final device in _advertised.values) {
      final known = _knownDevices[device.id];
      merged[device.id] = DiscoveredScooter(
        device: device.device,
        name: device.name,
        rssi: device.rssi,
        vida: true,
        bonded: device.bonded || (known?.bonded ?? false),
        connected: known?.connected ?? false,
      );
    }
    for (final device in _knownDevices.values) {
      merged.putIfAbsent(device.id, () => device);
    }
    return merged.values.toList();
  }

  void _publishScan(Iterable<DiscoveredScooter> devices) {
    if (_scanController.isClosed) return;
    final list = devices.toList()
      ..sort((a, b) {
        if (a.bonded != b.bonded) return a.bonded ? -1 : 1;
        final ra = a.rssi, rb = b.rssi;
        if (ra == null && rb == null) return a.name.compareTo(b.name);
        if (ra == null) return 1;
        if (rb == null) return -1;
        return rb.compareTo(ra);
      });
    _scanController.add(list);
  }

  Future<void> stopScan() async {
    try {
      if (FlutterBluePlus.isScanningNow) await FlutterBluePlus.stopScan();
    } catch (_) {}
    await _scanSub?.cancel();
    _scanSub = null;
  }

  /// Connects, then sets up the plaintext notifications. [pin] is only used for
  /// the Android bond; it is never logged.
  Future<bool> connect(
    BluetoothDevice device, {
    String? pin,
    String? name,
    bool autoConnect = true,
  }) async {
    await stopScan();
    await disconnect(userInitiated: true, quiet: true);
    _device = device;
    _pin = pin;
    _autoConnect = autoConnect;
    _deviceName = name ?? device.platformName;
    _disconnectingByUser = false;
    onLink(LinkPhase.connecting, deviceName: _deviceName);
    onLog('Connecting to $_deviceName');

    try {
      await device.connect(
        // FlutterBluePlus requires the licence to be stated at connect time.
        license: License.nonprofit,
        timeout: const Duration(seconds: 30),
        mtu: 247,
      );
      _connectionSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _onUnexpectedDisconnect();
        }
      });
      if (pin != null && pin.isNotEmpty) {
        try {
          final wasBonded = await device.bondState.first
              .timeout(const Duration(milliseconds: 600))
              .then((s) => s == BluetoothBondState.bonded)
              .catchError((_) => false);
          if (!wasBonded) {
            await device.createBond(
              pin: Uint8List.fromList(ascii.encode(pin)),
              timeout: 45,
            );
          }
        } catch (error) {
          onLog('Pairing did not complete: $error');
        }
      }
      await Future<void>.delayed(const Duration(seconds: 1));
      final services = await device.discoverServices();
      _characteristics.clear();
      for (final service in services) {
        for (final characteristic in service.characteristics) {
          _characteristics[characteristic.uuid] = characteristic;
        }
      }
      _event(
        'Services discovered · ${services.length} services, '
        '${_characteristics.length} characteristics',
      );
      if (!_characteristics.containsKey(VidaUuids.vehicleState) &&
          !_characteristics.containsKey(VidaUuids.statsFrames)) {
        throw StateError('Not a Vida TCU');
      }

      // Stage A: TCU heartbeat and basic info.
      final heartbeat = _characteristics[VidaUuids.tcuHeartbeat];
      if (heartbeat != null) {
        await heartbeat.setNotifyValue(true);
        _event('Subscribe ${VidaUuids.label(VidaUuids.tcuHeartbeat)}');
        _valueSubs.add(
          heartbeat.onValueReceived.listen((value) {
            _frame(BleFrameDirection.rx, VidaUuids.tcuHeartbeat, value);
            _heartbeatWatchdog?.cancel();
            _heartbeatWatchdog = Timer(
              const Duration(seconds: 30),
              _onUnexpectedDisconnect,
            );
            _queueWrite(VidaUuids.phoneHeartbeat, vidaHeartbeatReply(value));
          }),
        );
        _queueWrite(VidaUuids.phoneHeartbeat, const [0, 1]);
      }
      final infoChar = _characteristics[VidaUuids.info];
      if (infoChar != null) {
        try {
          final value = await infoChar.read();
          final info = _parseInfo(value);
          _frame(
            BleFrameDirection.rx,
            VidaUuids.info,
            _redactInfo(value),
            detail:
                'fw ${info['Firmware'] ?? '?'} · '
                'hw ${info['Hardware'] ?? '?'} · IMEI/VIN redacted',
          );
          onInfo(info);
        } catch (error) {
          _frame(
            BleFrameDirection.rx,
            VidaUuids.info,
            const <int>[],
            detail: 'read failed: $error',
            isError: true,
          );
          onLog('TCU info read failed: $error');
        }
      }

      await Future<void>.delayed(const Duration(seconds: 1));

      // Stage B: vehicle state, stats and handlebar indications.
      final state = _characteristics[VidaUuids.vehicleState];
      if (state != null) {
        await state.setNotifyValue(true);
        _event('Subscribe ${VidaUuids.label(VidaUuids.vehicleState)}');
        _valueSubs.add(
          state.onValueReceived.listen((value) {
            final decoded = decodeVidaVehicleState(value);
            _frame(
              BleFrameDirection.rx,
              VidaUuids.vehicleState,
              value,
              detail:
                  'ignition=${decoded.ignitionOn} '
                  'lock=${decoded.handleLocked} '
                  'limit=${decoded.speedLimitKmh ?? '?'}km/h',
            );
            onVehicle(decoded);
          }),
        );
        try {
          final value = await state.read();
          _frame(
            BleFrameDirection.rx,
            VidaUuids.vehicleState,
            value,
            detail: 'initial read',
          );
          onVehicle(decodeVidaVehicleState(value));
        } catch (_) {}
      }
      _queueWrite(VidaUuids.phoneOs, const [1]);

      final stats = _characteristics[VidaUuids.statsFrames];
      if (stats != null) {
        await stats.setNotifyValue(true);
        _event('Subscribe ${VidaUuids.label(VidaUuids.statsFrames)}');
        _valueSubs.add(stats.onValueReceived.listen(_onStatsFrame));
      }
      _queueWrite(VidaUuids.statsRequest, vidaStatsSubscribe(1, 200));

      final handlebar = _characteristics[VidaUuids.handlebar];
      if (handlebar != null) {
        try {
          await handlebar.setNotifyValue(true, forceIndications: true);
          _event('Subscribe ${VidaUuids.label(VidaUuids.handlebar)}');
          _valueSubs.add(handlebar.onValueReceived.listen(_onHandlebar));
        } catch (error) {
          _frame(
            BleFrameDirection.event,
            VidaUuids.handlebar,
            const <int>[],
            detail: 'subscribe failed: $error',
            isError: true,
          );
          onLog('Handlebar subscription failed: $error');
        }
      }

      _ready = true;
      onLink(LinkPhase.ready, deviceName: _deviceName);
      onLog('Scooter connected');
      _startPhoneTimer();
      _startMediaRefresh();
      _startStatsProbe();
      return true;
    } catch (error) {
      onLog('Connection failed: $error');
      final raw = error.toString();
      final message = raw.contains('Not a Vida TCU')
          ? 'This device is not a Vida TCU'
          : raw.toLowerCase().contains('permission')
          ? 'Allow Nearby devices to connect'
          : raw.contains('Bluetooth must be turned on')
          ? 'Turn Bluetooth on'
          : 'Couldn\'t reach the scooter';
      onLink(LinkPhase.idle, error: message);
      await disconnect(userInitiated: true, quiet: true);
      return false;
    }
  }

  void _onUnexpectedDisconnect() {
    if (_disconnectingByUser) return;
    final wasReady = _ready;
    _ready = false;
    _phoneTimer?.cancel();
    _mediaRefreshTimer?.cancel();
    _heartbeatWatchdog?.cancel();
    _stopStatsProbe();
    _valueSubs.clear();
    _characteristics.clear();
    if (wasReady) {
      onLog('Scooter link lost');
      onLink(LinkPhase.idle, reconnecting: true, error: 'Scooter link lost');
      if (_autoConnect && _device != null) {
        _scheduleReconnect();
      }
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 4), () async {
      final device = _device;
      if (device == null || _disconnectingByUser) return;
      onLog('Reconnecting');
      await connect(
        device,
        pin: _pin,
        name: _deviceName,
        autoConnect: _autoConnect,
      );
    });
  }

  Future<void> disconnect({
    bool userInitiated = false,
    bool quiet = false,
  }) async {
    _disconnectingByUser = userInitiated;
    _reconnectTimer?.cancel();
    _phoneTimer?.cancel();
    _mediaRefreshTimer?.cancel();
    _heartbeatWatchdog?.cancel();
    _stopStatsProbe();
    for (final sub in _valueSubs) {
      await sub.cancel();
    }
    _valueSubs.clear();
    _characteristics.clear();
    _ready = false;
    try {
      await _connectionSub?.cancel();
    } catch (_) {}
    _connectionSub = null;
    try {
      if (_device != null && _device!.isConnected) {
        await _device!.disconnect();
      }
    } catch (_) {}
    if (!quiet) {
      onLog('Disconnected');
      onLink(LinkPhase.idle);
    }
  }

  // ---------------------------------------------------------------- cluster

  void updatePhoneCues({
    CallPhase call = CallPhase.idle,
    int callDurationS = 0,
    int batteryBars = 3,
    int signal = 4,
    int unread = 0,
    int missed = 0,
  }) {
    _call = call;
    _callDurationS = callDurationS;
    _batteryBars = batteryBars;
    _signal = signal;
    _unread = unread;
    _missed = missed;
  }

  void sendNav(NavPreview nav) {
    if (!_ready) return;
    _queueWrite(VidaUuids.nav, vidaNavFrame(nav), attempts: 2);
  }

  void sendCaller(String? caller) {
    if (!_ready) return;
    _queueWrite(VidaUuids.caller, vidaCaller(caller ?? ''), attempts: 1);
  }

  /// Mirrors a call notification to the cluster immediately, not just on the
  /// next 1 Hz status tick.
  void setCallState(CallState call) {
    if (!_ready) return;
    _call = call.phase;
    if (call.phase == CallPhase.ringing || call.phase == CallPhase.active) {
      _activeMedia = null;
    }
    _callStartedAt = call.phase == CallPhase.active ? DateTime.now() : null;
    _callDurationS = call.phase == CallPhase.active
        ? call.durationS(DateTime.now())
        : 0;
    _queueWrite(
      VidaUuids.caller,
      vidaCaller(call.inCall ? call.name : ''),
      attempts: 1,
    );
    _queueWrite(
      VidaUuids.phoneStatus,
      vidaPhoneStatus(
        now: DateTime.now(),
        batteryBars: _batteryBars,
        signalLevel: _signal,
        call: _call,
        callDurationS: _callDurationS,
        unread: _unread,
        missedCalls: _missed,
      ),
      attempts: 1,
    );
  }

  void sendMusic(MediaState? media) {
    if (!_ready) return;
    _activeMedia = media;
    if (media == null) {
      _queueWrite(VidaUuids.song, List<int>.filled(28, 0), attempts: 2);
      _queueWrite(
        VidaUuids.musicState,
        vidaMusicState(playing: false, sessionActive: false),
        attempts: 2,
      );
      return;
    }
    _queueWrite(
      VidaUuids.musicState,
      vidaMusicState(
        playing: media.playing,
        progressPercent: (media.progressFraction * 100).round(),
      ),
      attempts: 2,
    );
    _queueWrite(
      VidaUuids.song,
      vidaSong(media.title, media.artist),
      attempts: 2,
    );
  }

  /// Keeps every stats tag fresh. The BMS stream is continuous; the other tags
  /// are one-shot requests repeated every ten seconds so a new log contains all
  /// of them within the fifteen-second window the rider asked for.
  void _startStatsProbe() {
    _stopStatsProbe();
    _probeAllStats();
    _statsProbeTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _probeAllStats(),
    );
  }

  void _stopStatsProbe() {
    _statsProbeTimer?.cancel();
    _statsProbeTimer = null;
    for (final timer in _statsProbeSteps) {
      timer.cancel();
    }
    _statsProbeSteps.clear();
  }

  void _probeAllStats() {
    if (!_ready) return;
    _statsProbeSteps.clear();
    // Tag 1 is the live battery stream. A 200 ms period matches what the TCU
    // already sends; the explicit request also restarts a stalled stream.
    _queueWrite(VidaUuids.statsRequest, vidaStatsSubscribe(1, 200));
    var delay = 100;
    for (final tag in VidaStatsTags.all.where((tag) => tag != 1)) {
      _statsProbeSteps.add(
        Timer(Duration(milliseconds: delay), () {
          if (_ready) {
            _queueWrite(VidaUuids.statsRequest, vidaStatsSubscribe(tag, 0));
          }
        }),
      );
      delay += 100;
    }
    // 0x0105 only notified seven times in the captured three-minute log.
    // A read after the subscription burst keeps ignition/mode/limit fresh.
    _statsProbeSteps.add(
      Timer(Duration(milliseconds: delay + 300), () {
        if (_ready) _queueRead(VidaUuids.vehicleState);
      }),
    );
  }

  void _startPhoneTimer() {
    _phoneTimer?.cancel();
    _phoneTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_ready) return;
      final now = DateTime.now();
      if (_call == CallPhase.active && _callStartedAt != null) {
        _callDurationS = now.difference(_callStartedAt!).inSeconds;
      }
      _queueWrite(
        VidaUuids.phoneStatus,
        vidaPhoneStatus(
          now: now,
          batteryBars: _batteryBars,
          signalLevel: _signal,
          call: _call,
          callDurationS: _callDurationS,
          unread: _unread,
          missedCalls: _missed,
        ),
        attempts: 1,
      );
    });
  }

  /// Some clusters only show a song while it is being refreshed. Repeat the
  /// last active media frame at a slow cadence; this is harmless on firmware
  /// that keeps it without a refresh.
  void _startMediaRefresh() {
    _mediaRefreshTimer?.cancel();
    _mediaRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_ready ||
          _activeMedia == null ||
          _call == CallPhase.ringing ||
          _call == CallPhase.active) {
        return;
      }
      sendMusic(_activeMedia);
    });
  }

  // ---------------------------------------------------------------- ingestion

  void _onStatsFrame(List<int> value) {
    if (value.isEmpty) return;
    final tag = value.first;
    final frame = decodeVidaBms(value);
    onStats?.call(tag, List<int>.from(value));
    _frame(
      BleFrameDirection.rx,
      VidaUuids.statsFrames,
      value,
      detail: VidaStatsTags.summary(tag, value),
    );
    if (_seenStatsTags.add(tag)) {
      onLog('Stats ${VidaStatsTags.label(tag)} · ${value.length} bytes');
    }
    if (frame != null) onBattery(batteryFromFrame(frame, DateTime.now()));
  }

  void _onHandlebar(List<int> value) {
    if (value.length < 3) {
      _frame(
        BleFrameDirection.rx,
        VidaUuids.handlebar,
        value,
        detail: 'short frame',
      );
      return;
    }
    final now = DateTime.now();
    if (_lastButtonAt != null &&
        now.difference(_lastButtonAt!) < const Duration(milliseconds: 300) &&
        _lastButtonFrame != null &&
        _listEquals(_lastButtonFrame!, value)) {
      return;
    }
    _lastButtonAt = now;
    _lastButtonFrame = List<int>.from(value);
    final action = decodeHandlebar(value);
    _frame(
      BleFrameDirection.rx,
      VidaUuids.handlebar,
      value,
      detail: action == null ? 'no button decoded' : 'button: $action',
    );
    if (action != null) onButton?.call(action);
  }

  Map<String, String> _parseInfo(List<int> bytes) {
    String field(int start, int end) {
      if (bytes.length <= start) return '';
      final slice = bytes.sublist(start, end.clamp(start, bytes.length));
      return String.fromCharCodes(slice.where((b) => b > 0)).trim();
    }

    final info = <String, String>{};
    final firmware = field(32, 35);
    final protocol = field(36, 39);
    final hardware = field(39, 40);
    if (firmware.isNotEmpty) info['Firmware'] = firmware;
    if (hardware.isNotEmpty) info['Hardware'] = hardware;
    if (protocol.isNotEmpty) info['Protocol'] = protocol;
    return info;
  }

  // ---------------------------------------------------------------- writes

  void _queueWrite(Guid uuid, List<int> data, {int attempts = 3}) {
    final characteristic = _characteristics[uuid];
    if (characteristic == null) return;
    final payload = List<int>.from(data);
    _frame(
      BleFrameDirection.tx,
      uuid,
      payload,
      detail: attempts > 1 ? 'queued · up to $attempts attempts' : '',
    );
    _writeChain = _writeChain.then((_) async {
      for (var attempt = 0; attempt < attempts; attempt++) {
        try {
          await characteristic.write(payload, timeout: 5);
          return;
        } catch (error) {
          if (attempt == attempts - 1) {
            _frame(
              BleFrameDirection.tx,
              uuid,
              payload,
              detail: 'write failed: $error',
              isError: true,
            );
            onLog('Write ${VidaUuids.label(uuid)} failed: $error');
          }
        }
      }
    });
  }

  /// Serialised GATT read. Stats and vehicle state are notify-only in the
  /// wild, so a periodic read is used as a freshness fallback.
  void _queueRead(Guid uuid, {String detail = 'periodic refresh'}) {
    final characteristic = _characteristics[uuid];
    if (characteristic == null) return;
    _writeChain = _writeChain.then((_) async {
      try {
        final value = await characteristic.read(timeout: 5);
        _frame(BleFrameDirection.rx, uuid, value, detail: detail);
        if (uuid == VidaUuids.vehicleState) {
          final decoded = decodeVidaVehicleState(value);
          if (decoded.odometerKm != null || decoded.speedLimitKmh != null) {
            onVehicle(decoded);
          }
        }
      } catch (error) {
        _frame(
          BleFrameDirection.rx,
          uuid,
          const <int>[],
          detail: 'read failed: $error',
          isError: true,
        );
      }
    });
  }

  // ---------------------------------------------------------------- diagnostics

  /// Manual TCU info read used by the communication-log screen.
  Future<void> readInfo() async {
    final infoChar = _characteristics[VidaUuids.info];
    if (infoChar == null) {
      onLog('TCU info is not available on this link');
      return;
    }
    try {
      final value = await infoChar.read();
      final info = _parseInfo(value);
      _frame(
        BleFrameDirection.rx,
        VidaUuids.info,
        _redactInfo(value),
        detail:
            'manual read · fw ${info['Firmware'] ?? '?'} · '
            'IMEI/VIN redacted',
      );
      onInfo(info);
    } catch (error) {
      _frame(
        BleFrameDirection.rx,
        VidaUuids.info,
        const <int>[],
        detail: 'manual read failed: $error',
        isError: true,
      );
      onLog('TCU info read failed: $error');
    }
  }

  /// Asks the TCU for every stats tag; the BMS keeps streaming at 200 ms.
  Future<void> requestStats() async {
    if (!_ready) {
      onLog('Connect the scooter first');
      return;
    }
    _probeAllStats();
    onLog('All stats requested');
  }

  /// Sends a heartbeat reply by hand, useful when checking the link.
  Future<void> sendHeartbeat() async {
    if (!_ready) {
      onLog('Connect the scooter first');
      return;
    }
    _queueWrite(VidaUuids.phoneHeartbeat, const [0, 1], attempts: 1);
    onLog('Heartbeat sent');
  }

  /// Sends a short sample call to the cluster, then clears it. Only writes the
  /// same plaintext frames the app uses during a real call.
  Future<void> sendTestCall() async {
    if (!_ready) {
      onLog('Connect the scooter first');
      return;
    }
    // Keep the 1 Hz status frame in the ringing state too. Otherwise the next
    // periodic write clears the call bit before the cluster can show it.
    _call = CallPhase.ringing;
    _callStartedAt = null;
    _callDurationS = 0;
    _queueWrite(VidaUuids.caller, vidaCaller('Test call'), attempts: 1);
    _queueWrite(
      VidaUuids.phoneStatus,
      vidaPhoneStatus(
        now: DateTime.now(),
        batteryBars: _batteryBars,
        signalLevel: _signal,
        call: CallPhase.ringing,
      ),
      attempts: 1,
    );
    onLog('Test call sent to the cluster');
    _resetTestCues(clearNav: false, clearMusic: false);
  }

  /// Sends a short sample turn to the cluster, then clears it.
  Future<void> sendTestNavigation() async {
    if (!_ready) {
      onLog('Connect the scooter first');
      return;
    }
    _queueWrite(
      VidaUuids.nav,
      vidaNavFrame(
        NavPreview(
          active: true,
          maneuver: Maneuver.right,
          distanceM: 200,
          road: 'Test road',
        ),
      ),
      attempts: 1,
    );
    onLog('Test navigation sent to the cluster');
    _resetTestCues(clearCall: false, clearMusic: false);
  }

  /// Sends a short sample song to the cluster, then clears it.
  Future<void> sendTestMusic() async {
    if (!_ready) {
      onLog('Connect the scooter first');
      return;
    }
    _activeMedia = MediaState(
      title: 'Test song',
      artist: 'MyScooty',
      playing: true,
      duration: const Duration(minutes: 3),
      onScooter: true,
    );
    _queueWrite(VidaUuids.song, vidaSong('Test song', 'MyScooty'), attempts: 1);
    _queueWrite(
      VidaUuids.musicState,
      vidaMusicState(playing: true, progressPercent: 10),
      attempts: 1,
    );
    onLog('Test song sent to the cluster');
    _resetTestCues(clearCall: false, clearNav: false);
  }

  /// Clears any sample cues left on the display.
  void clearTestCues() {
    if (!_ready) {
      onLog('Connect the scooter first');
      return;
    }
    _resetTestCues();
    onLog('Cluster cues cleared');
  }

  void _resetTestCues({
    bool clearCall = true,
    bool clearNav = true,
    bool clearMusic = true,
  }) {
    _testCueTimer?.cancel();
    _testCueTimer = Timer(const Duration(seconds: 6), () {
      if (!_ready) return;
      if (clearCall) {
        _call = CallPhase.idle;
        _callStartedAt = null;
        _callDurationS = 0;
        _queueWrite(VidaUuids.caller, vidaCaller(''), attempts: 1);
        _queueWrite(
          VidaUuids.phoneStatus,
          vidaPhoneStatus(
            now: DateTime.now(),
            batteryBars: _batteryBars,
            signalLevel: _signal,
          ),
          attempts: 1,
        );
      }
      if (clearNav) {
        _queueWrite(
          VidaUuids.nav,
          vidaNavFrame(const NavPreview(active: false)),
          attempts: 1,
        );
      }
      if (clearMusic) {
        _activeMedia = null;
        _queueWrite(VidaUuids.song, List<int>.filled(28, 0), attempts: 1);
        _queueWrite(
          VidaUuids.musicState,
          vidaMusicState(playing: false, sessionActive: false),
          attempts: 1,
        );
      }
      onLog('Test cue cleared');
    });
  }

  Future<void> dispose() async {
    _testCueTimer?.cancel();
    _mediaRefreshTimer?.cancel();
    _stopStatsProbe();
    await disconnect(userInitiated: true, quiet: true);
    await stopScan();
    await _scanController.close();
  }
}

bool _listEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String? decodeHandlebar(List<int> bytes) {
  final b0 = bytes[0];
  final b1 = bytes[1];
  final b2 = bytes[2];
  final call = b0 & 0x0F;
  if (call == 1) return 'answer';
  if (call == 2) return 'reject';
  final callVolume = (b0 >> 4) & 0x03;
  if (callVolume == 0) return 'call_volume_up';
  if (callVolume == 1) return 'call_volume_down';
  final musicVolume = (b0 >> 6) & 0x03;
  if (musicVolume == 0) return 'volume_up';
  if (musicVolume == 1) return 'volume_down';
  final music = (b1 >> 3) & 0x07;
  switch (music) {
    case 0:
      return 'play_pause';
    case 1:
      return 'next';
    case 2:
      return 'previous';
    case 3:
      return 'mute';
  }
  final voice = b2 & 0x07;
  if (voice == 1) return 'assistant';
  if (voice == 2) return 'assistant_cancel';
  return null;
}
