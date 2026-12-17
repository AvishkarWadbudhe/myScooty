import 'dart:math' as math;

bool _eq(Object? a, Object? b) => a == b;

// ---------------------------------------------------------------- link and battery

enum LinkPhase { idle, connecting, ready }

/// One line in the app ↔ scooter communication log. Raw GATT traffic uses TX
/// (phone → scooter) and RX (scooter → phone); app-level milestones use event.
enum BleFrameDirection { tx, rx, event }

class BleFrame {
  const BleFrame({
    required this.at,
    required this.direction,
    required this.label,
    this.bytes = const <int>[],
    this.detail = '',
    this.isError = false,
  });

  final DateTime at;
  final BleFrameDirection direction;
  final String label;
  final List<int> bytes;
  final String detail;
  final bool isError;

  String get arrow => switch (direction) {
    BleFrameDirection.tx => '→',
    BleFrameDirection.rx => '←',
    BleFrameDirection.event => '•',
  };

  String get hex => Fmt.hex(bytes);

  /// Printable bytes only, with dots for control characters. Song and caller
  /// frames are ASCII, so this makes them readable next to the hex.
  String get ascii {
    if (bytes.isEmpty) return '';
    return String.fromCharCodes(
      bytes.map((byte) => byte >= 0x20 && byte <= 0x7E ? byte : 0x2E),
    );
  }

  /// Full line for the exported text file.
  String format([String? device]) {
    final parts = <String>[
      '${Fmt.logStamp(at)} $arrow $label',
      if (device != null && device.isNotEmpty) '    device: $device',
      if (bytes.isNotEmpty) ...[
        '    hex: $hex',
        if (ascii.trim().isNotEmpty) '    txt: $ascii',
      ],
      if (detail.isNotEmpty) '    $detail',
      if (isError) '    ERROR',
    ];
    return parts.join('\n');
  }
}

/// Last frame seen for one stats tag (1 = BMS, 2 = dynamics, …).
class StatsSnapshot {
  const StatsSnapshot({
    required this.tag,
    required this.bytes,
    required this.updatedAt,
    this.summary = '',
  });

  final int tag;
  final List<int> bytes;
  final DateTime updatedAt;
  final String summary;

  String get hex => Fmt.hex(bytes);
}

/// One pack (or the scooter total) as last reported; null = never reported.
class PackSnapshot {
  const PackSnapshot({
    this.soc,
    this.health,
    this.energy,
    this.temperatureC,
    this.status,
    this.updatedAt = 0,
  });

  final double? soc;
  final double? health;
  final double? energy;
  final double? temperatureC;

  /// Raw BMS status: 4 = drive, 0/2 = standby.
  final int? status;
  final int updatedAt;

  PackSnapshot copyWith({
    double? soc,
    double? health,
    double? energy,
    double? temperatureC,
    int? status,
    int? updatedAt,
  }) {
    return PackSnapshot(
      soc: soc ?? this.soc,
      health: health ?? this.health,
      energy: energy ?? this.energy,
      temperatureC: temperatureC ?? this.temperatureC,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class BatterySnapshot {
  const BatterySnapshot({
    this.total = const PackSnapshot(),
    this.front = const PackSnapshot(),
    this.rear = const PackSnapshot(),
    this.fresh = false,
    this.charging = false,
    this.chargeTimeRaw,
  });

  final PackSnapshot total;
  final PackSnapshot front;
  final PackSnapshot rear;

  /// A recent total charge reading while the link is up.
  final bool fresh;
  final bool charging;

  /// Raw 12-bit charge-time field from BMS bytes 7–8 (units not yet
  /// validated on the VX2 Go 3.4). Kept as reported; never fabricate a time.
  final int? chargeTimeRaw;

  bool get hasData =>
      total.updatedAt > 0 || front.updatedAt > 0 || rear.updatedAt > 0;

  double? get soc => total.soc;

  /// Total state of charge, or the pack average while the total is missing.
  double? get socOrPackAverage {
    if (total.soc != null) return total.soc;
    final f = front.soc;
    final r = rear.soc;
    if (f != null && r != null) return (f + r) / 2;
    return f ?? r;
  }

  double? get health =>
      total.health ??
      (front.health != null && rear.health != null
          ? (front.health! + rear.health!) / 2
          : front.health ?? rear.health);

  double? get temperatureC {
    final values = [
      front.temperatureC,
      rear.temperatureC,
    ].whereType<double>().toList();
    if (values.isEmpty) return total.temperatureC;
    return values.reduce(math.max);
  }

  double? get imbalance {
    final a = front.soc;
    final b = rear.soc;
    if (a == null || b == null) return null;
    return (a - b).abs();
  }

  BatterySnapshot copyWith({
    PackSnapshot? total,
    PackSnapshot? front,
    PackSnapshot? rear,
    bool? fresh,
    bool? charging,
    int? chargeTimeRaw,
  }) {
    return BatterySnapshot(
      total: total ?? this.total,
      front: front ?? this.front,
      rear: rear ?? this.rear,
      fresh: fresh ?? this.fresh,
      charging: charging ?? this.charging,
      chargeTimeRaw: chargeTimeRaw ?? this.chargeTimeRaw,
    );
  }
}

enum DriveState {
  unknown('—'),
  standby('Standby'),
  drive('Drive'),
  charging('Charging');

  const DriveState(this.label);
  final String label;

  static DriveState of(int? status, bool charging) {
    if (charging) return DriveState.charging;
    if (status == 4) return DriveState.drive;
    if (status == 0 || status == 2) return DriveState.standby;
    return DriveState.unknown;
  }
}

/// Riding mode reported by the vehicle state, with the top speed it allows.
///
/// The TCU sends a raw mode nibble but does not name the modes. The raw codes
/// are mapped 0/1/2 → Eco/Ride/Sport (inferred); when a speed limit is present
/// that is a more reliable hint. Riders can override the detected mode in More.
enum RideMode {
  eco('Eco', 45, 99),
  ride('Ride', 70, 70),
  sport('Sport', 80, 60);

  const RideMode(this.label, this.topSpeedKmh, this.fullChargeKm);

  final String label;
  final int topSpeedKmh;

  /// Range shown by the scooter at 100% in this mode.
  final int fullChargeKm;

  /// Range relative to Eco, using the scooter's displayed full-charge ranges
  /// instead of a generic speed curve: Eco 99 km, Ride 70 km, Sport 60 km.
  double get rangeFactor => fullChargeKm / 99;

  static RideMode? fromName(String? name) {
    for (final mode in RideMode.values) {
      if (mode.name == name) return mode;
    }
    return null;
  }

  static RideMode? fromRaw(int? raw) => switch (raw) {
    0 => eco,
    1 => ride,
    2 => sport,
    _ => null,
  };

  static RideMode? fromSpeedLimit(int? kmh) {
    if (kmh == null || kmh <= 0) return null;
    if (kmh <= 50) return eco;
    if (kmh <= 75) return ride;
    return sport;
  }
}

class VehicleStatus {
  const VehicleStatus({
    this.ignitionOn,
    this.handleLocked,
    this.immobilised,
    this.speedLimitKmh,
    this.odometerKm,
    this.rideModeCode,
    this.regenerationLevel,
    this.accelerationLevel,
  });

  final bool? ignitionOn;
  final bool? handleLocked;
  final bool? immobilised;
  final int? speedLimitKmh;
  final double? odometerKm;

  /// Raw rides-mode nibble from 0x0105 byte 2 (names are not in the protocol).
  final int? rideModeCode;

  /// Raw regeneration / acceleration nibbles from 0x0105 byte 3.
  final int? regenerationLevel;
  final int? accelerationLevel;

  VehicleStatus copyWith({
    bool? ignitionOn,
    bool? handleLocked,
    bool? immobilised,
    int? speedLimitKmh,
    double? odometerKm,
    int? rideModeCode,
    int? regenerationLevel,
    int? accelerationLevel,
  }) {
    return VehicleStatus(
      ignitionOn: ignitionOn ?? this.ignitionOn,
      handleLocked: handleLocked ?? this.handleLocked,
      immobilised: immobilised ?? this.immobilised,
      speedLimitKmh: speedLimitKmh ?? this.speedLimitKmh,
      odometerKm: odometerKm ?? this.odometerKm,
      rideModeCode: rideModeCode ?? this.rideModeCode,
      regenerationLevel: regenerationLevel ?? this.regenerationLevel,
      accelerationLevel: accelerationLevel ?? this.accelerationLevel,
    );
  }
}

/// Where a telemetry value came from. Locally calculated values (range, GPS
/// speed and recorded odometer) must stay distinguishable from ECU reported
/// readings.
enum VidaTelemetrySource {
  ecuReported('ECU reported'),
  locallyCalculated('Locally calculated');

  const VidaTelemetrySource(this.label);
  final String label;
}

/// Confidence level from the VIDA VX2 Go 3.4 communication specification.
enum VidaConfidence {
  observed('OBSERVED'),
  reference('REFERENCE'),
  validated('VALIDATED'),
  unconfirmed('UNCONFIRMED');

  const VidaConfidence(this.label);
  final String label;
}

/// Single protocol-level telemetry snapshot. Unknown values stay null rather
/// than being fabricated as zero; callers use [isStale] instead of treating
/// old readings as live.
class VidaTelemetry {
  const VidaTelemetry({
    this.connected = false,
    this.lastUpdated,
    this.batteryChargePercent,
    this.batteryHealthPercent,
    this.batteryTemperatureC,
    this.batteryVoltageV,
    this.batteryCurrentA,
    this.pack1,
    this.pack2,
    this.speedKmh,
    this.odometerKm,
    this.rideMode,
    this.estimatedRangeKm,
    this.charging = false,
    this.chargeTimeRaw,
    this.source = VidaTelemetrySource.locallyCalculated,
    this.confidence = VidaConfidence.unconfirmed,
  });

  final bool connected;
  final DateTime? lastUpdated;
  final double? batteryChargePercent;
  final double? batteryHealthPercent;
  final double? batteryTemperatureC;

  /// Not yet validated on VX2 Go 3.4: remains null until captured.
  final double? batteryVoltageV;
  final double? batteryCurrentA;
  final PackSnapshot? pack1;
  final PackSnapshot? pack2;
  final double? speedKmh;
  final double? odometerKm;
  final RideMode? rideMode;
  final double? estimatedRangeKm;
  final bool charging;
  final int? chargeTimeRaw;
  final VidaTelemetrySource source;
  final VidaConfidence confidence;

  bool isStale(DateTime now, {Duration maxAge = const Duration(seconds: 5)}) {
    final at = lastUpdated;
    if (at == null) return true;
    return now.difference(at) > maxAge;
  }
}

class RangeEstimate {
  const RangeEstimate({
    required this.km,
    required this.estimated,
    required this.kmPerPercent,
    required this.learned,
    this.mode,
    double? baseKmPerPercent,
  }) : baseKmPerPercent = baseKmPerPercent ?? kmPerPercent;

  final double km;
  final bool estimated;

  /// Efficiency after applying the current riding mode.
  final double kmPerPercent;

  /// Learned efficiency before the mode adjustment.
  final double baseKmPerPercent;
  final bool learned;
  final RideMode? mode;

  /// Range under another riding mode, using the same state of charge.
  double kmFor(RideMode other, double soc) =>
      (soc * baseKmPerPercent * other.rangeFactor).floorToDouble();
}

// ---------------------------------------------------------------- places and rides

class GeoPoint {
  const GeoPoint(this.lat, this.lng);
  final double lat;
  final double lng;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && _eq(lat, other.lat) && _eq(lng, other.lng);

  @override
  int get hashCode => Object.hash(lat, lng);
}

class Ride {
  const Ride({
    required this.id,
    required this.start,
    required this.end,
    required this.distanceM,
    required this.durationS,
    required this.peakKmh,
    required this.avgKmh,
    this.socStart,
    this.socEnd,
    required this.startPlace,
    required this.endPlace,
    required this.track,
    this.speeds = const [],
    this.mode,
  });

  final String id;
  final DateTime start;
  final DateTime end;
  final double distanceM;
  final int durationS;
  final double peakKmh;
  final double avgKmh;
  final double? socStart;
  final double? socEnd;
  final String startPlace;
  final String endPlace;
  final List<GeoPoint> track;

  /// Speed samples for the detail chart (km/h).
  final List<double> speeds;

  /// Riding mode while this ride was recorded, when the scooter reported one.
  final RideMode? mode;

  double? get batteryUsed {
    final a = socStart;
    final b = socEnd;
    if (a == null || b == null) return null;
    final used = a - b;
    return used >= 0 ? used : null;
  }

  String get title => '$startPlace → $endPlace';

  Map<String, Object?> toJson() => {
    'id': id,
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'distanceM': distanceM,
    'durationS': durationS,
    'peakKmh': peakKmh,
    'avgKmh': avgKmh,
    'socStart': socStart,
    'socEnd': socEnd,
    'startPlace': startPlace,
    'endPlace': endPlace,
    'track': track.map((p) => [p.lat, p.lng]).toList(),
    'speeds': speeds,
    'mode': mode?.name,
  };

  static Ride fromJson(Map<String, Object?> json) {
    final track = <GeoPoint>[];
    for (final raw in (json['track'] as List? ?? const [])) {
      final pair = raw as List;
      track.add(
        GeoPoint((pair[0] as num).toDouble(), (pair[1] as num).toDouble()),
      );
    }
    return Ride(
      id: json['id'] as String,
      start: DateTime.fromMillisecondsSinceEpoch(json['start'] as int),
      end: DateTime.fromMillisecondsSinceEpoch(json['end'] as int),
      distanceM: (json['distanceM'] as num).toDouble(),
      durationS: (json['durationS'] as num).toInt(),
      peakKmh: (json['peakKmh'] as num).toDouble(),
      avgKmh: (json['avgKmh'] as num).toDouble(),
      socStart: (json['socStart'] as num?)?.toDouble(),
      socEnd: (json['socEnd'] as num?)?.toDouble(),
      startPlace: json['startPlace'] as String? ?? 'Start',
      endPlace: json['endPlace'] as String? ?? 'Finish',
      track: track,
      speeds: ((json['speeds'] as List?) ?? const [])
          .map((v) => (v as num).toDouble())
          .toList(),
      mode: RideMode.fromName(json['mode'] as String?),
    );
  }
}

class ChargingSession {
  const ChargingSession({
    required this.start,
    required this.end,
    required this.socStart,
    required this.socEnd,
    required this.percentPerHour,
  });

  final DateTime start;
  final DateTime end;
  final double socStart;
  final double socEnd;
  final double percentPerHour;

  int get durationS => end.difference(start).inSeconds;

  Map<String, Object?> toJson() => {
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'socStart': socStart,
    'socEnd': socEnd,
    'percentPerHour': percentPerHour,
  };

  static ChargingSession fromJson(Map<String, Object?> json) {
    return ChargingSession(
      start: DateTime.fromMillisecondsSinceEpoch(json['start'] as int),
      end: DateTime.fromMillisecondsSinceEpoch(json['end'] as int),
      socStart: (json['socStart'] as num).toDouble(),
      socEnd: (json['socEnd'] as num).toDouble(),
      percentPerHour: (json['percentPerHour'] as num).toDouble(),
    );
  }
}

class TelemetryPoint {
  const TelemetryPoint({
    required this.time,
    this.socFront,
    this.socRear,
    this.rangeKm,
    this.temperatureC,
    this.health,
    this.balance,
  });

  final DateTime time;
  final double? socFront;
  final double? socRear;
  final double? rangeKm;
  final double? temperatureC;
  final double? health;
  final double? balance;

  double? get soc {
    final a = socFront;
    final b = socRear;
    if (a != null && b != null) return (a + b) / 2;
    return a ?? b;
  }
}

/// Live ride being recorded.
class RideState {
  const RideState({
    this.riding = false,
    this.distanceM = 0,
    this.durationS = 0,
    this.peakKmh = 0,
    this.avgKmh = 0,
    this.socStart,
    this.startedAt,
    this.gpsFix = false,
    this.startPlace,
    this.revision = 0,
    this.charging,
  });

  final bool riding;
  final double distanceM;
  final int durationS;
  final double peakKmh;
  final double avgKmh;
  final double? socStart;
  final DateTime? startedAt;
  final bool gpsFix;
  final String? startPlace;
  final int revision;
  final ChargingLive? charging;

  RideState copyWith({
    bool? riding,
    double? distanceM,
    int? durationS,
    double? peakKmh,
    double? avgKmh,
    double? socStart,
    DateTime? startedAt,
    bool? gpsFix,
    String? startPlace,
    int? revision,
    ChargingLive? charging,
    bool clearCharging = false,
  }) {
    return RideState(
      riding: riding ?? this.riding,
      distanceM: distanceM ?? this.distanceM,
      durationS: durationS ?? this.durationS,
      peakKmh: peakKmh ?? this.peakKmh,
      avgKmh: avgKmh ?? this.avgKmh,
      socStart: socStart ?? this.socStart,
      startedAt: startedAt ?? this.startedAt,
      gpsFix: gpsFix ?? this.gpsFix,
      startPlace: startPlace ?? this.startPlace,
      revision: revision ?? this.revision,
      charging: clearCharging ? null : charging ?? this.charging,
    );
  }
}

class ChargingLive {
  const ChargingLive({
    required this.start,
    required this.socStart,
    required this.socEnd,
    required this.durationS,
    required this.percentPerHour,
  });

  final DateTime start;
  final double socStart;
  final double socEnd;
  final int durationS;
  final double percentPerHour;

  double get gained => socEnd - socStart;
}

class ParkedSpot {
  const ParkedSpot({
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.time,
    this.place,
  });

  final double lat;
  final double lng;
  final double accuracyM;
  final DateTime time;
  final String? place;

  Map<String, Object?> toJson() => {
    'lat': lat,
    'lng': lng,
    'accuracyM': accuracyM,
    'time': time.millisecondsSinceEpoch,
    'place': place,
  };

  static ParkedSpot fromJson(Map<String, Object?> json) => ParkedSpot(
    lat: (json['lat'] as num).toDouble(),
    lng: (json['lng'] as num).toDouble(),
    accuracyM: (json['accuracyM'] as num?)?.toDouble() ?? 10,
    time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int),
    place: json['place'] as String?,
  );
}

// ---------------------------------------------------------------- navigation

enum Maneuver {
  straight,
  slightLeft,
  left,
  sharpLeft,
  slightRight,
  right,
  sharpRight,
  uTurnLeft,
  uTurnRight,
  keepLeft,
  keepRight,
  merge,
  forkLeft,
  forkRight,
  rampLeft,
  rampRight,
  roundabout,
  ferry,
  wrongWay,
  destination,
  depart,
  unknown;

  bool get isLeft =>
      this == slightLeft ||
      this == left ||
      this == sharpLeft ||
      this == uTurnLeft ||
      this == keepLeft ||
      this == forkLeft ||
      this == rampLeft;

  static Maneuver fromGoogleTitle(String title) {
    final t = title.toLowerCase();
    if (t.contains('destination') || t.contains('arrive')) {
      return Maneuver.destination;
    }
    if (t.contains('u-turn') || t.contains('u turn')) {
      return t.contains('right') ? Maneuver.uTurnRight : Maneuver.uTurnLeft;
    }
    if (t.contains('roundabout')) return Maneuver.roundabout;
    if (t.contains('keep left')) return Maneuver.keepLeft;
    if (t.contains('keep right')) return Maneuver.keepRight;
    if (t.contains('slight left')) return Maneuver.slightLeft;
    if (t.contains('slight right')) return Maneuver.slightRight;
    if (t.contains('sharp left')) return Maneuver.sharpLeft;
    if (t.contains('sharp right')) return Maneuver.sharpRight;
    if (t.contains('merge')) return Maneuver.merge;
    if (t.contains('fork')) {
      return t.contains('left') ? Maneuver.forkLeft : Maneuver.forkRight;
    }
    if (t.contains('ramp')) {
      return t.contains('left') ? Maneuver.rampLeft : Maneuver.rampRight;
    }
    if (t.contains('ferry')) return Maneuver.ferry;
    if (t.contains('left')) return Maneuver.left;
    if (t.contains('right')) return Maneuver.right;
    if (t.contains('head') ||
        t.contains('continue') ||
        t.contains('straight')) {
      return Maneuver.straight;
    }
    return Maneuver.unknown;
  }
}

class NavPreview {
  const NavPreview({
    this.active = false,
    this.maneuver = Maneuver.unknown,
    this.distanceM,
    this.road,
    this.remainingM,
    this.remainingMin,
    this.arrival,
    this.onScooter = false,
    this.instruction,
    this.updatedAt,
  });

  final bool active;
  final Maneuver maneuver;
  final double? distanceM;
  final String? road;
  final double? remainingM;
  final int? remainingMin;
  final DateTime? arrival;
  final bool onScooter;
  final String? instruction;
  final DateTime? updatedAt;

  double? get rangeSpareKm {
    if (!active) return null;
    return null;
  }

  NavPreview copyWith({
    bool? active,
    Maneuver? maneuver,
    double? distanceM,
    String? road,
    double? remainingM,
    int? remainingMin,
    DateTime? arrival,
    bool? onScooter,
    String? instruction,
    DateTime? updatedAt,
  }) {
    return NavPreview(
      active: active ?? this.active,
      maneuver: maneuver ?? this.maneuver,
      distanceM: distanceM ?? this.distanceM,
      road: road ?? this.road,
      remainingM: remainingM ?? this.remainingM,
      remainingMin: remainingMin ?? this.remainingMin,
      arrival: arrival ?? this.arrival,
      onScooter: onScooter ?? this.onScooter,
      instruction: instruction ?? this.instruction,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

// ---------------------------------------------------------------- phone cues

enum PhoneEventKind { navigation, media, call }

/// One notification-derived cue from Android. The native listener sends these
/// over the existing notification event channel.
class PhoneEvent {
  const PhoneEvent({
    required this.kind,
    required this.active,
    this.title = '',
    this.text = '',
    this.subText = '',
    this.name = '',
    this.playing = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.phase = 'idle',
    this.postedAt,
    this.preview,
  });

  final PhoneEventKind kind;
  final bool active;
  final String title;
  final String text;
  final String subText;
  final String name;
  final bool playing;
  final int positionMs;
  final int durationMs;
  final String phase;
  final DateTime? postedAt;
  final NavPreview? preview;
}

// ---------------------------------------------------------------- phone media and calls

class MediaState {
  const MediaState({
    required this.title,
    required this.artist,
    required this.playing,
    this.progress = Duration.zero,
    this.duration = Duration.zero,
    this.onScooter = false,
  });

  final String title;
  final String artist;
  final bool playing;
  final Duration progress;
  final Duration duration;
  final bool onScooter;

  double get progressFraction {
    if (duration.inMilliseconds <= 0) return 0;
    return (progress.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  MediaState copyWith({
    String? title,
    String? artist,
    bool? playing,
    Duration? progress,
    Duration? duration,
    bool? onScooter,
  }) {
    return MediaState(
      title: title ?? this.title,
      artist: artist ?? this.artist,
      playing: playing ?? this.playing,
      progress: progress ?? this.progress,
      duration: duration ?? this.duration,
      onScooter: onScooter ?? this.onScooter,
    );
  }
}

enum CallPhase { idle, ringing, active, ended }

class CallState {
  const CallState({
    this.phase = CallPhase.idle,
    this.name = '',
    this.connectedAt,
    this.outgoing = false,
    this.onScooter = false,
  });

  final CallPhase phase;
  final String name;
  final DateTime? connectedAt;
  final bool outgoing;
  final bool onScooter;

  bool get inCall => phase == CallPhase.ringing || phase == CallPhase.active;

  int durationS(DateTime now) => connectedAt == null
      ? 0
      : math.max(0, now.difference(connectedAt!).inSeconds);
}

// ---------------------------------------------------------------- settings

enum Feature { directions, music, calls, handlebar, autoConnect }

/// Persisted appearance choices. Kept free of Flutter types so storage and
/// state can use them without importing the UI layer.
enum AppThemeMode {
  system('System'),
  light('Light'),
  dark('Dark');

  const AppThemeMode(this.label);
  final String label;
}

enum AccentTheme {
  mint('Mint'),
  ember('Ember'),
  ocean('Ocean'),
  violet('Violet'),
  aurora('Aurora');

  const AccentTheme(this.label);
  final String label;

  /// Accent selected on a fresh install and when a saved value is unreadable.
  static const AccentTheme defaultAccent = AccentTheme.mint;
}

enum AppAlert { range, chargeTarget, chargeStopped, parking, messageSender }

class SavedScooter {
  const SavedScooter({
    required this.id,
    required this.name,
    required this.bleName,
    this.pin,
    this.brand = 'Vida',
    this.lastUsed,
  });

  /// Bluetooth remote id (MAC on Android).
  final String id;
  final String name;
  final String bleName;
  final String? pin;
  final String brand;
  final DateTime? lastUsed;

  SavedScooter copyWith({String? name, String? pin, DateTime? lastUsed}) {
    return SavedScooter(
      id: id,
      name: name ?? this.name,
      bleName: bleName,
      pin: pin ?? this.pin,
      brand: brand,
      lastUsed: lastUsed ?? this.lastUsed,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'bleName': bleName,
    'pin': pin,
    'brand': brand,
    'lastUsed': lastUsed?.millisecondsSinceEpoch,
  };

  static SavedScooter fromJson(Map<String, Object?> json) => SavedScooter(
    id: json['id'] as String,
    name: json['name'] as String? ?? 'My scooter',
    bleName: json['bleName'] as String? ?? 'HMC',
    pin: json['pin'] as String?,
    brand: json['brand'] as String? ?? 'Vida',
    lastUsed: json['lastUsed'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(json['lastUsed'] as int),
  );
}

class NfcTag {
  const NfcTag(this.value);
  final String value;
}

// ---------------------------------------------------------------- formatting helpers

abstract final class Fmt {
  static const none = '—';

  static String decimal(double value, [int digits = 1]) {
    if (value.isNaN || value.isInfinite) return none;
    if (digits == 0) return value.round().toString();
    return value.toStringAsFixed(digits);
  }

  /// 62 m → 62 m, 4.28 km → 4.3 km, 32 km → 32 km.
  static String distance(double meters) {
    if (meters.isNaN) return none;
    final km = meters / 1000;
    if (km < 1) return '${meters.round()} m';
    if (km < 10) return '${km.toStringAsFixed(1)} km';
    return '${km.round()} km';
  }

  static String distanceValue(double meters) =>
      distance(meters).split(' ').first;

  static String distanceUnit(double meters) => distance(meters).split(' ').last;

  /// m:ss under an hour, then h:mm.
  static String timer(int seconds) {
    final s = math.max(0, seconds);
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}';
    return '$m:${sec.toString().padLeft(2, '0')}';
  }

  static String duration(int seconds) {
    final s = math.max(0, seconds);
    if (s < 60) return '${s}s';
    final m = s ~/ 60;
    if (m < 60) return '$m min';
    final h = m ~/ 60;
    final rem = m % 60;
    return rem == 0 ? '${h}h' : '${h}h ${rem}m';
  }

  static String speed(double kmh) => '${kmh.round()} km/h';

  static String clock(DateTime time) {
    final local = time.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String hex(List<int> bytes) => bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');

  /// Millisecond-precision time for the communication log.
  static String logTime(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    String three(int value) => value.toString().padLeft(3, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}.${three(local.millisecond)}';
  }

  /// Sortable local timestamp for exported log files.
  static String logStamp(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}.${local.millisecond.toString().padLeft(3, '0')}';
  }

  static String dayOfWeek(DateTime time) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[time.weekday - 1];
  }

  static String monthShort(DateTime time) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[time.month - 1];
  }

  static String date(DateTime time) => '${time.day} ${monthShort(time)}';

  static String dateLong(DateTime time) =>
      '${dayOfWeek(time)} ${time.day} ${monthShort(time)}';

  static String ago(DateTime time, DateTime now) {
    final diff = now.difference(time);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24 && time.day == now.day) {
      return 'today, ${clock(time)}';
    }
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    if (time.year == yesterday.year &&
        time.month == yesterday.month &&
        time.day == yesterday.day) {
      return 'yesterday, ${clock(time)}';
    }
    return '${date(time)}, ${clock(time)}';
  }

  static String parkedAgo(DateTime time, DateTime now) {
    final diff = now.difference(time);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (time.day == now.day &&
        time.month == now.month &&
        time.year == now.year) {
      return 'at ${clock(time)}';
    }
    return '${dateLong(time)}, ${clock(time)}';
  }

  static String weekdayShort(DateTime time) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[time.weekday - 1];
  }
}

/// "12 km spare", "Tight · 3 km spare", "Short by 4 km".
enum RangeLevel { ok, tight, short }

class RangeVerdict {
  const RangeVerdict(
    this.level,
    this.label,
    this.spareWholeKm,
    this.shortWholeKm,
  );
  final RangeLevel level;
  final String label;
  final int spareWholeKm;
  final int shortWholeKm;
}
