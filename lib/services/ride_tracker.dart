import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';

/// Records a ride from the phone's GPS while the app is in the foreground.
class RideTracker {
  RideTracker({
    required this.onPoint,
    required this.onState,
    required this.onError,
  });

  final void Function(GeoPoint point, double speedKmh) onPoint;
  final void Function(RideState state) onState;
  final void Function(String message) onError;

  StreamSubscription<Position>? _subscription;
  bool _riding = false;
  DateTime? _startedAt;
  String? _startPlace;
  double _distanceM = 0;
  double _peakKmh = 0;
  double _socStart = 0;
  int _revision = 0;
  GeoPoint? _last;
  DateTime? _lastTime;
  final List<double> _speeds = [];
  final List<GeoPoint> _track = [];
  int _gpsFixCount = 0;

  bool get riding => _riding;
  List<GeoPoint> get track => List.unmodifiable(_track);
  List<double> get speeds => List.unmodifiable(_speeds);
  bool get hasGps => _gpsFixCount > 0;

  Future<bool> permissionGranted() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      onError('Location is off for MyScooty');
      return false;
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      onError('Rides are not recorded: location is off');
      return false;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      onError('Phone location is off');
      return false;
    }
    return true;
  }

  Future<void> start({double socStart = 0, String? place}) async {
    if (_riding) return;
    if (!await permissionGranted()) return;
    _riding = true;
    _startedAt = DateTime.now();
    _startPlace = place;
    _distanceM = 0;
    _peakKmh = 0;
    _socStart = socStart;
    _last = null;
    _lastTime = null;
    _track.clear();
    _speeds.clear();
    _gpsFixCount = 0;
    _revision++;
    _subscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 5,
          ),
        ).listen(
          _onPosition,
          onError: (Object error) {
            onError('GPS: $error');
          },
        );
    _emit();
  }

  void _onPosition(Position position) {
    if (!_riding) return;
    final accuracy = position.accuracy;
    if (accuracy > 40) return;
    final point = GeoPoint(position.latitude, position.longitude);
    final now = position.timestamp;
    final doppler = position.speed * 3.6;
    var speed = doppler.isFinite && doppler >= 0 ? doppler : 0.0;
    var step = 0.0;

    if (_last != null && _lastTime != null) {
      step = haversineM(_last!, point);
      final dt = now.difference(_lastTime!).inMilliseconds / 1000;
      if (dt > 0) {
        final derived = step / dt * 3.6;
        if (!doppler.isFinite || doppler <= 1) speed = derived;
        // Ignore impossible jumps (tunnels, bad fixes).
        if (derived > 120) return;
      }
    }
    if (speed > 0) {
      speed = speed.clamp(0, 120);
    }
    if (step >= 1 && step < 500) {
      _distanceM += step;
    }
    _last = point;
    _lastTime = now;
    _track.add(point);
    if (_track.length > 3000) _track.removeAt(0);
    if (speed >= 1) {
      _speeds.add(speed);
      if (_speeds.length > 600) _speeds.removeAt(0);
      _peakKmh = math.max(_peakKmh, speed);
    }
    _gpsFixCount++;
    onPoint(point, speed);
    _emit();
  }

  void _emit() {
    if (!_riding) return;
    final started = _startedAt;
    final elapsed = started == null
        ? 0
        : DateTime.now().difference(started).inSeconds;
    onState(
      RideState(
        riding: true,
        distanceM: _distanceM,
        durationS: elapsed,
        peakKmh: _peakKmh,
        avgKmh: elapsed > 0 ? _distanceM / 1000 / (elapsed / 3600) : 0,
        socStart: _socStart,
        startedAt: started,
        gpsFix: _gpsFixCount > 0,
        startPlace: _startPlace,
        revision: _revision,
      ),
    );
  }

  /// Stops and returns the finished ride, or null when nothing was recorded.
  Future<Ride?> stop({double? socEnd, String? endPlace}) async {
    if (!_riding) return null;
    _riding = false;
    await _subscription?.cancel();
    _subscription = null;
    final started = _startedAt;
    final track = List<GeoPoint>.from(_track);
    final distance = _distanceM;
    final duration = started == null
        ? 0
        : DateTime.now().difference(started).inSeconds;
    _startedAt = null;
    if (started == null || distance < 250 || duration < 60) {
      onState(const RideState());
      return null;
    }
    final ride = Ride(
      id: 'ride-${started.millisecondsSinceEpoch}',
      start: started,
      end: started.add(Duration(seconds: duration)),
      distanceM: distance,
      durationS: duration,
      peakKmh: _peakKmh,
      avgKmh: duration > 0 ? distance / 1000 / (duration / 3600) : 0,
      socStart: _socStart > 0 ? _socStart : null,
      socEnd: socEnd,
      startPlace: _startPlace ?? 'Start',
      endPlace: endPlace ?? 'Finish',
      track: track,
      speeds: List<double>.from(_speeds),
    );
    onState(const RideState());
    return ride;
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
