import 'dart:math' as math;

import '../models/models.dart';

/// Pure ride, range and navigation helpers (no Flutter imports).

const double earthRadiusM = 6371000;

double haversineM(GeoPoint a, GeoPoint b) {
  final dLat = _rad(b.lat - a.lat);
  final dLng = _rad(b.lng - a.lng);
  final lat1 = _rad(a.lat);
  final lat2 = _rad(b.lat);
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * earthRadiusM * math.asin(math.min(1, math.sqrt(h)));
}

double _rad(double degrees) => degrees * math.pi / 180;

double bearingDeg(GeoPoint a, GeoPoint b) {
  final lat1 = _rad(a.lat);
  final lat2 = _rad(b.lat);
  final dLng = _rad(b.lng - a.lng);
  final y = math.sin(dLng) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

class TrackBounds {
  const TrackBounds(this.minLat, this.maxLat, this.minLng, this.maxLng);
  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;

  static TrackBounds? of(List<GeoPoint> points) {
    if (points.isEmpty) return null;
    var minLat = points.first.lat, maxLat = points.first.lat;
    var minLng = points.first.lng, maxLng = points.first.lng;
    for (final p in points) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    // Keep a minimum span so a short ride still fills the canvas.
    const minSpan = 0.0015;
    final latSpan = math.max(maxLat - minLat, minSpan);
    final lngSpan = math.max(maxLng - minLng, minSpan);
    final latMid = (minLat + maxLat) / 2;
    final lngMid = (minLng + maxLng) / 2;
    return TrackBounds(
      latMid - latSpan / 2,
      latMid + latSpan / 2,
      lngMid - lngSpan / 2,
      lngMid + lngSpan / 2,
    );
  }
}

// ---------------------------------------------------------------- range

abstract final class RangeModel {
  /// The scooter shows 99 km in Eco at 100%, so Eco is 0.99 km/%.
  static const double defaultKmPerPercent = 0.99;
  static const double minKmPerPercent = 0.70;
  static const double maxKmPerPercent = 1.60;
  static const double minRideKm = 3.0;
  static const double minUsedPoints = 2.0;
  static const double alpha = 0.3;

  static double clamp(double value) =>
      value.clamp(minKmPerPercent, maxKmPerPercent);
}

class LearnedEfficiency {
  const LearnedEfficiency(this.kmPerPercent, this.learned, this.rides);
  final double kmPerPercent;
  final bool learned;
  final int rides;
}

/// EWMA of km per charge point over qualifying rides, oldest first.
LearnedEfficiency learnEfficiency(List<Ride> rides) {
  final qualifying = rides.where((ride) {
    final used = ride.batteryUsed;
    // Rides saved before modes were recorded must not overwrite the calibrated
    // baseline; new rides always carry the mode reported by the scooter.
    return ride.mode != null &&
        ride.distanceM >= RangeModel.minRideKm * 1000 &&
        used != null &&
        used >= RangeModel.minUsedPoints;
  }).toList()..sort((a, b) => a.start.compareTo(b.start));

  var value = RangeModel.defaultKmPerPercent;
  var count = 0;
  for (final ride in qualifying) {
    final used = ride.batteryUsed!;
    // Normalise a Ride/Sport ride to its Eco-equivalent km/% so fast rides do
    // not drag the shared baseline down.
    final sample = RangeModel.clamp(
      ride.distanceM / 1000 / used / ride.mode!.rangeFactor,
    );
    value = count == 0 ? sample : value + RangeModel.alpha * (sample - value);
    count++;
  }
  return LearnedEfficiency(RangeModel.clamp(value), count > 0, count);
}

RangeEstimate? estimateRange(
  BatterySnapshot battery,
  LearnedEfficiency efficiency, {
  RideMode? mode,
}) {
  final soc = battery.socOrPackAverage;
  if (soc == null) return null;
  final factor = mode?.rangeFactor ?? 1.0;
  final kmPerPercent = efficiency.kmPerPercent * factor;
  final km = (soc * kmPerPercent).floorToDouble();
  return RangeEstimate(
    km: km,
    estimated: !efficiency.learned,
    kmPerPercent: kmPerPercent,
    baseKmPerPercent: efficiency.kmPerPercent,
    learned: efficiency.learned,
    mode: mode,
  );
}

/// "Can I make it?" — 5 km reserve, ±1 km hysteresis.
RangeVerdict? rangeVerdict(
  double? remainingKm,
  double? rangeKm, {
  RangeVerdict? previous,
}) {
  if (remainingKm == null || rangeKm == null) return null;
  var spare = rangeKm - remainingKm - 5;
  if (previous != null && (spare - previous.spareWholeKm).abs() < 1) {
    spare = previous.spareWholeKm.toDouble();
  }
  final whole = spare.round();
  if (whole >= 3) {
    return RangeVerdict(RangeLevel.ok, '$whole km spare', whole, 0);
  }
  if (whole >= 0) {
    return RangeVerdict(RangeLevel.tight, 'Tight · $whole km spare', whole, 0);
  }
  return RangeVerdict(RangeLevel.short, 'Short by ${-whole} km', 0, -whole);
}

/// Charge rate in %/h after a session has run for a while.
abstract final class ChargeEta {
  static const int rateAfterS = 600;

  static int? minutesToFull(double? soc, double? percentPerHour) {
    if (soc == null || percentPerHour == null || percentPerHour <= 0) {
      return null;
    }
    if (soc >= 100) return 0;
    return ((100 - soc) / percentPerHour * 60).round();
  }
}

// ---------------------------------------------------------------- road names

const _abbreviations = {
  'road': 'Rd',
  'street': 'St',
  'lane': 'Ln',
  'avenue': 'Ave',
  'boulevard': 'Blvd',
  'drive': 'Dr',
  'highway': 'Hwy',
  'square': 'Sq',
  'cross': 'X',
};

const _honorifics = {'sri', 'shri', 'swami', 'dr', 'mr', 'mrs'};

const _generics = {'road', 'street', 'lane', 'rd', 'st', 'ln', 'ave', 'blvd'};

/// Shortens a road name to fit the scooter display (~9 characters).
String shortRoadName(String? name, {int maxChars = 9}) {
  if (name == null) return '';
  final cleaned = name
      .replaceAll(RegExp(r'[^A-Za-z0-9 ]'), ' ')
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .where((word) => !_honorifics.contains(word.toLowerCase()))
      .toList();
  if (cleaned.isEmpty) return '';
  final words = cleaned
      .map((word) => _abbreviations[word.toLowerCase()] ?? word)
      .toList();
  // Drop generic suffixes while at least one distinctive token remains.
  while (words.length > 1 && _generics.contains(words.last.toLowerCase())) {
    words.removeLast();
  }
  var joined = words.join(' ');
  if (joined.length <= maxChars) return joined;
  // Prefer the most distinctive tokens (longest first) within the budget.
  final ranked = [...words]..sort((a, b) => b.length.compareTo(a.length));
  final picked = <String>[];
  var length = 0;
  for (final word in ranked) {
    final add = picked.isEmpty ? word.length : word.length + 1;
    if (length + add <= maxChars) {
      picked.add(word);
      length += add;
    }
  }
  if (picked.isEmpty) {
    return '${words.first.substring(0, math.min(maxChars - 1, words.first.length))}…';
  }
  joined = picked.join(' ');
  if (joined.length > maxChars) {
    joined = '${joined.substring(0, maxChars - 1)}…';
  }
  return joined;
}

/// "Then R", "Then left", "Then rdbt" — the hint Maps gives for the next turn.
String thenHint(Maneuver next, {int maxChars = 9}) {
  final hint = switch (next) {
    Maneuver.left || Maneuver.slightLeft || Maneuver.sharpLeft => 'Then L',
    Maneuver.right || Maneuver.slightRight || Maneuver.sharpRight => 'Then R',
    Maneuver.keepLeft => 'Then kp L',
    Maneuver.keepRight => 'Then kp R',
    Maneuver.uTurnLeft || Maneuver.uTurnRight => 'Then U',
    Maneuver.roundabout => 'Then rdbt',
    Maneuver.straight => 'Then straight',
    _ => 'Then',
  };
  return hint.length <= maxChars ? hint : hint.substring(0, maxChars);
}

// ---------------------------------------------------------------- ride summaries

class RideTotals {
  const RideTotals(this.distanceM, this.rides, this.topKmh, this.seconds);
  final double distanceM;
  final int rides;
  final double topKmh;
  final int seconds;
}

RideTotals totalsOf(List<Ride> rides) {
  var distance = 0.0;
  var top = 0.0;
  var seconds = 0;
  for (final ride in rides) {
    distance += ride.distanceM;
    top = math.max(top, ride.peakKmh);
    seconds += ride.durationS;
  }
  return RideTotals(distance, rides.length, top, seconds);
}

/// Buckets points into at most [buckets] averages (oldest first).
List<double> bucketAverages(
  List<TelemetryPoint> points,
  double? Function(TelemetryPoint) value,
  int buckets,
) {
  final values = points.map(value).whereType<double>().toList();
  if (values.isEmpty) return const [];
  if (values.length <= buckets) return values;
  final out = <double>[];
  for (var i = 0; i < buckets; i++) {
    final start = (i * values.length / buckets).floor();
    final end = ((i + 1) * values.length / buckets).ceil().clamp(
      start + 1,
      values.length,
    );
    final slice = values.sublist(start, end);
    out.add(slice.reduce((a, b) => a + b) / slice.length);
  }
  return out;
}

String weekdayName(DateTime time) {
  const days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return days[time.weekday - 1];
}
