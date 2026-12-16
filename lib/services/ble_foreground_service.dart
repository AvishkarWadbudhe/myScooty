import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Dart side of the Android foreground service that owns the GATT link, the
/// GPS ride and the parked spot while the scooter is connected.
///
/// On other platforms every call is a safe no-op: the in-app `VidaBleService`
/// and `RideTracker` keep working there.
class BleForegroundService {
  BleForegroundService({required this.onEvent});

  final void Function(Map<String, Object?> event) onEvent;

  static const _methodChannel = MethodChannel('myscooty/ble_service');
  static const _eventChannel = EventChannel('myscooty/ble_service/events');

  StreamSubscription<dynamic>? _subscription;
  bool _listening = false;

  void listen() {
    if (_listening) return;
    _listening = true;
    _subscription = _eventChannel.receiveBroadcastStream().listen(
      (dynamic raw) {
        if (raw is Map) onEvent(raw.cast<String, Object?>());
      },
      onError: (Object _) {
        // The Android side is optional; the in-app link remains available.
      },
    );
  }

  Future<bool> start({
    required String deviceId,
    required String name,
    String? pin,
    String? place,
  }) async {
    // Android will refuse to start the service without an active notification.
    if (defaultTargetPlatform == TargetPlatform.android) {
      final status = await Permission.notification.status;
      if (status.isDenied) await Permission.notification.request();
    }
    try {
      final started = await _methodChannel.invokeMethod<bool>('start', {
        'deviceId': deviceId,
        'deviceName': name,
        'pin': pin,
        'startPlace': place,
      });
      return started ?? false;
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  Future<void> stop() => _call('stop');

  Future<void> stopRide() => _call('stopRide');

  Future<void> replay() => _call('replay');

  Future<Map<String, Object?>> status() async {
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>('status');
      if (raw is Map) return raw.cast<String, Object?>();
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {
    }
    return const {'running': false, 'phase': 'idle'};
  }

  /// Reads the raw preference values from the Android side. The Flutter
  /// SharedPreferences cache does not see writes made by the foreground service.
  Future<Map<String, Object?>> storedData() async {
    try {
      final raw = await _methodChannel.invokeMethod<dynamic>('storedData');
      if (raw is Map) return raw.cast<String, Object?>();
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {
    }
    return const {};
  }

  /// Writes a plaintext cluster frame built by `vida_protocol.dart`.
  Future<bool> write(String uuid, List<int> bytes) async {
    try {
      final ok = await _methodChannel.invokeMethod<bool>('write', {
        'uuid': uuid,
        'bytes': bytes,
      });
      return ok ?? false;
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  Future<void> setCues({
    int batteryBars = 3,
    int signalLevel = 4,
    int callCode = 0,
    int callDurationS = 0,
    int unread = 0,
    int missedCalls = 0,
  }) =>
      _call('setCues', {
        'batteryBars': batteryBars,
        'signalLevel': signalLevel,
        'callCode': callCode,
        'callDurationS': callDurationS,
        'unread': unread,
        'missedCalls': missedCalls,
      });

  Future<void> readInfo() => _call('readInfo');

  Future<void> requestStats() => _call('requestStats');

  Future<void> _call(String method, [Map<String, Object?>? args]) async {
    try {
      await _methodChannel.invokeMethod<void>(method, args);
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {
    }
  }

  void dispose() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _listening = false;
  }
}
