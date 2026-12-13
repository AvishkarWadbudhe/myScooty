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
  int _callDurationS = 0;
  int _batteryBars = 3;
  int _signal = 4;
  int _unread = 0;
  int _missed = 0;

  Stream<List<DiscoveredScooter>> get scanResults => _scanController.stream;
  bool get isBusy => _ready;
  bool get scanning => FlutterBluePlus.isScanningNow;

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
      if (!_characteristics.containsKey(VidaUuids.vehicleState) &&
          !_characteristics.containsKey(VidaUuids.statsFrames)) {
        throw StateError('Not a Vida TCU');
      }

      // Stage A: TCU heartbeat and basic info.
      final heartbeat = _characteristics[VidaUuids.tcuHeartbeat];
      if (heartbeat != null) {
        await heartbeat.setNotifyValue(true);
        _valueSubs.add(
          heartbeat.onValueReceived.listen((value) {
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
          onInfo(_parseInfo(value));
        } catch (error) {
          onLog('TCU info read failed: $error');
        }
      }

      await Future<void>.delayed(const Duration(seconds: 1));

      // Stage B: vehicle state, stats and handlebar indications.
      final state = _characteristics[VidaUuids.vehicleState];
      if (state != null) {
        await state.setNotifyValue(true);
        _valueSubs.add(
          state.onValueReceived.listen((value) {
            onVehicle(decodeVidaVehicleState(value));
          }),
        );
        try {
          onVehicle(decodeVidaVehicleState(await state.read()));
        } catch (_) {}
      }
      _queueWrite(VidaUuids.phoneOs, const [1]);

      final stats = _characteristics[VidaUuids.statsFrames];
      if (stats != null) {
        await stats.setNotifyValue(true);
        _valueSubs.add(stats.onValueReceived.listen(_onStatsFrame));
      }
      _queueWrite(VidaUuids.statsRequest, vidaStatsSubscribe(1, 200));

      final handlebar = _characteristics[VidaUuids.handlebar];
      if (handlebar != null) {
        try {
          await handlebar.setNotifyValue(true, forceIndications: true);
          _valueSubs.add(handlebar.onValueReceived.listen(_onHandlebar));
        } catch (error) {
          onLog('Handlebar subscription failed: $error');
        }
      }

      _ready = true;
      onLink(LinkPhase.ready, deviceName: _deviceName);
      onLog('Scooter connected');
      _startPhoneTimer();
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
    _heartbeatWatchdog?.cancel();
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
    _heartbeatWatchdog?.cancel();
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

  void sendMusic(MediaState? media) {
    if (!_ready) return;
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

  void _startPhoneTimer() {
    _phoneTimer?.cancel();
    _phoneTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_ready) return;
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
    });
  }

  // ---------------------------------------------------------------- ingestion

  void _onStatsFrame(List<int> value) {
    final frame = decodeVidaBms(value);
    if (frame == null) {
      onLog('Stats ${value.isEmpty ? '?' : value.first}: ${value.length} B');
      return;
    }
    onBattery(batteryFromFrame(frame, DateTime.now()));
  }

  void _onHandlebar(List<int> value) {
    if (value.length < 3) return;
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
    _writeChain = _writeChain.then((_) async {
      for (var attempt = 0; attempt < attempts; attempt++) {
        try {
          await characteristic.write(data, timeout: 5);
          return;
        } catch (error) {
          if (attempt == attempts - 1) {
            onLog('Write ${uuid.str.substring(4, 8)} failed: $error');
          }
        }
      }
    });
  }

  Future<void> dispose() async {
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
