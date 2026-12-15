import 'dart:math' as math;

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/models.dart';

/// Stats tags seen on 0x0402. Tag 1 is the BMS stream; the rest are probed so
/// their frames can be shown and decoded over time.
abstract final class VidaStatsTags {
  static const int bms = 1;
  static const List<int> all = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13];

  static String label(int tag) => switch (tag) {
    1 => 'BMS',
    2 => 'Dynamics',
    3 => 'Static',
    4 => 'EV faults',
    5 => 'Motor',
    6 => 'Temperature',
    7 => 'GNSS',
    8 => 'IMU',
    9 => 'Alerts',
    10 => 'Network',
    11 => 'ECU',
    12 => 'ICE faults',
    13 => 'Status',
    _ => 'Tag $tag',
  };

  static String summary(int tag, List<int> bytes) {
    if (tag == 1) {
      final bms = decodeVidaBms(bytes);
      if (bms != null) {
        final soc = bms.total.soc?.toStringAsFixed(1) ?? '?';
        final temp = bms.total.temperatureC?.toStringAsFixed(1) ?? '?';
        return 'BMS · total $soc% · $temp °C · status ${bms.total.status}';
      }
    }
    return '${label(tag)} · ${bytes.length} bytes';
  }
}

/// Hero Vida TCU protocol, based on public interoperability notes. Only the
/// plaintext channels are used; the encrypted command service is never touched.
abstract final class VidaUuids {
  static final Guid serviceInfo = Guid('1e5af1a3-fab3-4e33-aafb-331e781ed789');
  static final Guid serviceCluster = Guid(
    '76f2f660-db96-4e05-a871-53d0e4524e50',
  );
  static final Guid serviceStats = Guid('f453986a-82b7-4fac-8ee8-c1e4caf75c79');

  static final Guid info = _short(0x0101);
  static final Guid phoneOs = _short(0x0102);
  static final Guid phoneHeartbeat = _short(0x0103);
  static final Guid tcuHeartbeat = _short(0x0104);
  static final Guid vehicleState = _short(0x0105);
  static final Guid esyncState = _short(0x0106);

  static final Guid phoneStatus = _short(0x0301);
  static final Guid caller = _short(0x0302);
  static final Guid nav = _short(0x0303);
  static final Guid musicState = _short(0x0304);
  static final Guid song = _short(0x0305);
  static final Guid handlebar = _short(0x0306);
  static final Guid voice = _short(0x0307);

  static final Guid statsRequest = _short(0x0401);
  static final Guid statsFrames = _short(0x0402);

  static Guid _short(int value) {
    final hex = value.toRadixString(16).padLeft(4, '0');
    return Guid('0000$hex-0000-1000-8000-00805f9b34fb');
  }

  /// Readable name for a characteristic or service UUID in the traffic log.
  static String label(Guid uuid) {
    // `str` is shortened for 16-bit UUIDs (e.g. "0103"); `str128` always has
    // the full 36-character form, which is what the log needs to label.
    final id = uuid.str128.toLowerCase();
    final short = id.substring(4, 8).toUpperCase();
    final name = switch (short) {
      '0101' => 'info',
      '0102' => 'phoneOs',
      '0103' => 'phoneHeartbeat',
      '0104' => 'tcuHeartbeat',
      '0105' => 'vehicleState',
      '0106' => 'esyncState',
      '0301' => 'phoneStatus',
      '0302' => 'caller',
      '0303' => 'nav',
      '0304' => 'musicState',
      '0305' => 'song',
      '0306' => 'handlebar',
      '0307' => 'voice',
      '0401' => 'statsRequest',
      '0402' => 'statsFrames',
      _ => null,
    };
    if (name != null) return '$name (0x$short)';
    if (id == serviceInfo.str128.toLowerCase()) return 'serviceInfo';
    if (id == serviceCluster.str128.toLowerCase()) return 'serviceCluster';
    if (id == serviceStats.str128.toLowerCase()) return 'serviceStats';
    return 'gatt ${uuid.str128.substring(0, 8)}';
  }

  /// The service UUID a Vida TCU advertises.
  static final Guid advertisementService = serviceInfo;
}

class VidaPackFrame {
  const VidaPackFrame({
    required this.health,
    required this.soc,
    required this.energy,
    required this.temperatureC,
    required this.status,
  });

  final double? health;
  final double? soc;
  final double? energy;
  final double? temperatureC;
  final int? status;
}

class VidaBmsFrame {
  const VidaBmsFrame({
    required this.total,
    required this.front,
    required this.rear,
    required this.charging,
  });

  final VidaPackFrame total;
  final VidaPackFrame front;
  final VidaPackFrame rear;
  final bool charging;
}

/// Decodes a 26-byte stats frame with tag 1 (BMS).
VidaBmsFrame? decodeVidaBms(List<int> bytes) {
  if (bytes.length < 26 || bytes[0] != 1) return null;

  int u16(int index) => (bytes[index] << 8) | bytes[index + 1];

  double? percent(int index) {
    if (index + 1 >= bytes.length) return null;
    final raw = u16(index);
    if (raw == 0 || raw > 0x2710) return null;
    final value = raw / 100;
    return value <= 100 ? value : value / 10;
  }

  double? temp(int index) {
    if (index + 1 >= bytes.length) return null;
    final raw = u16(index);
    if (raw == 0) return null;
    final value = raw / 100 - 40;
    // Pack 1 occasionally sends a -39.6 °C placeholder.
    return value < -30 || value > 90 ? null : value;
  }

  VidaPackFrame pack(int base) => VidaPackFrame(
    health: percent(base),
    soc: percent(base + 2),
    energy: percent(base + 4),
    temperatureC: temp(base + 6),
    status: bytes[base + 7] >> 4,
  );

  final status = bytes[8] & 0x0F;
  final pack1Status = bytes[9] >> 4;
  final pack2Status = bytes[9] & 0x0F;
  final totalSoc = percent(3);
  final front = pack(10);
  final rear = pack(18);
  final total = VidaPackFrame(
    health: percent(1),
    soc: totalSoc,
    energy: null,
    temperatureC: temp(5),
    status: status,
  );
  // Status 3 is a short transition between drive and standby; treating it as
  // charging made the cluster badge flicker. Only the explicit charge state
  // (1) is used here. A sustained rising SOC is added by AppState.
  final charging = status == 1 || pack1Status == 1 || pack2Status == 1;
  return VidaBmsFrame(
    total: total,
    front: VidaPackFrame(
      health: front.health,
      soc: front.soc,
      energy: front.energy,
      temperatureC: front.temperatureC,
      status: pack1Status,
    ),
    rear: VidaPackFrame(
      health: rear.health,
      soc: rear.soc,
      energy: rear.energy,
      temperatureC: rear.temperatureC,
      status: pack2Status,
    ),
    charging: charging,
  );
}

BatterySnapshot batteryFromFrame(VidaBmsFrame frame, DateTime now) {
  PackSnapshot pack(VidaPackFrame p) => PackSnapshot(
    soc: p.soc,
    health: p.health,
    energy: p.energy,
    temperatureC: p.temperatureC,
    status: p.status,
    updatedAt: now.millisecondsSinceEpoch,
  );
  return BatterySnapshot(
    total: pack(frame.total),
    front: pack(frame.front),
    rear: pack(frame.rear),
    fresh: true,
    charging: frame.charging,
  );
}

/// 6-byte vehicle state frame (0x0105).
VehicleStatus decodeVidaVehicleState(List<int> bytes) {
  if (bytes.length < 5) return const VehicleStatus();
  final b0 = bytes[0];
  final lock = (b0 >> 2) & 0x0F;
  final speedLimit = bytes[4];
  final rideMode = bytes.length > 2 ? (bytes[2] >> 4) & 0x0F : null;
  return VehicleStatus(
    ignitionOn: (b0 & 0x80) != 0,
    immobilised: (b0 & 0x40) != 0,
    handleLocked: lock == 1,
    speedLimitKmh: speedLimit > 0 ? speedLimit : null,
    rideModeCode: rideMode,
  );
}

// ---------------------------------------------------------------- frames out

const _turnSymbols = <Maneuver, int>{
  Maneuver.wrongWay: 0x42,
  Maneuver.slightLeft: 0x43,
  Maneuver.slightRight: 0x44,
  Maneuver.sharpLeft: 0x45,
  Maneuver.sharpRight: 0x46,
  Maneuver.straight: 0x47,
  Maneuver.destination: 0x48,
  Maneuver.left: 0x49,
  Maneuver.right: 0x4A,
  Maneuver.rampLeft: 0x4B,
  Maneuver.rampRight: 0x4C,
  Maneuver.roundabout: 0x4E,
  Maneuver.uTurnLeft: 0x4F,
  Maneuver.uTurnRight: 0x50,
  Maneuver.forkLeft: 0x51,
  Maneuver.forkRight: 0x52,
  Maneuver.merge: 0x56,
  Maneuver.keepRight: 0x58,
  Maneuver.ferry: 0x59,
  Maneuver.keepLeft: 0x5A,
};

int turnSymbol(Maneuver maneuver) =>
    _turnSymbols[maneuver] ?? _turnSymbols[Maneuver.straight]!;

List<int> _ascii(String value, int length) {
  const replacements = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'å': 'a',
    'ã': 'a',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'ö': 'o',
    'õ': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
    'ß': 'ss',
  };
  final out = <int>[];
  for (final rune in value.toLowerCase().runes) {
    var char = String.fromCharCode(rune);
    char = replacements[char] ?? char;
    final code = char.codeUnitAt(0);
    final keep = (code >= 0x20 && code <= 0x7E) || char == '+';
    out.add(keep ? code : 0x5F);
  }
  final bytes = out.take(length).toList();
  while (bytes.length < length) {
    bytes.add(0);
  }
  return bytes;
}

/// 27-byte turn-by-turn frame (0x0303). [active] false sends the closing frame.
List<int> vidaNavFrame(NavPreview nav, {DateTime? now}) {
  final frame = List<int>.filled(27, 0);
  if (!nav.active) {
    // Closing frame: active cleared, 12 AM, distance 0, straight, empty road.
    frame[4] = turnSymbol(Maneuver.straight);
    return frame;
  }
  final distanceM = nav.distanceM ?? 0;
  final useMeters = distanceM < 1000;
  var distance = useMeters ? distanceM.round() : (distanceM / 100).round();
  distance = distance.clamp(0, 0xFFFF);

  final arrival =
      (nav.arrival ??
              (now ?? DateTime.now()).add(
                Duration(minutes: nav.remainingMin ?? 0),
              ))
          .toLocal();
  var hour = arrival.hour % 12;
  if (hour == 0) hour = 12;
  final pm = arrival.hour >= 12;

  frame[0] = (useMeters ? 1 : 0) | (1 << 2) | ((hour & 0x0F) << 4);
  frame[1] = arrival.minute & 0xFF;
  frame[2] = (distance >> 8) & 0xFF;
  frame[3] = distance & 0xFF;
  frame[4] = turnSymbol(nav.maneuver);
  frame[5] = pm ? (1 << 4) : 0;
  final remainingMin = nav.remainingMin ?? 0;
  frame[6] = (remainingMin ~/ 60) & 0xFF;
  frame[7] = turnSymbol(Maneuver.straight);
  final remainingTenths = ((nav.remainingM ?? 0) / 100).round().clamp(
    0,
    0xFFFF,
  );
  frame[8] = (remainingTenths >> 8) & 0xFF;
  frame[9] = remainingTenths & 0xFF;
  frame[10] = remainingMin % 60;
  final road = _ascii(nav.road ?? '', 14);
  for (var i = 0; i < 14; i++) {
    frame[13 + i] = road[i];
  }
  return frame;
}

/// 8-byte phone-status frame (0x0301), sent once a second.
List<int> vidaPhoneStatus({
  required DateTime now,
  int batteryBars = 3,
  int signalLevel = 4,
  CallPhase call = CallPhase.idle,
  int callDurationS = 0,
  bool headset = false,
  int unread = 0,
  int missedCalls = 0,
  bool unreadAlert = false,
}) {
  final frame = List<int>.filled(8, 0);
  frame[0] =
      (headset ? 1 : 0) |
      (unreadAlert ? 1 << 1 : 0) |
      (1 << 2) |
      ((batteryBars & 0x07) << 3);
  final callCode = switch (call) {
    CallPhase.idle => 0,
    CallPhase.ringing => 1,
    CallPhase.active => 3,
    CallPhase.ended => 4,
  };
  frame[1] =
      (signalLevel & 0x07) |
      ((callCode & 0x07) << 3) |
      (unread > 0 ? 1 << 6 : 0);
  frame[2] = 1 | ((now.second & 0x3F) << 1);
  frame[3] = now.minute & 0xFF;
  frame[4] = now.hour & 0xFF;
  frame[5] = (unread.clamp(0, 15)) | ((missedCalls.clamp(0, 15)) << 4);
  frame[6] = (callDurationS >> 8) & 0xFF;
  frame[7] = callDurationS & 0xFF;
  return frame;
}

/// 14-byte caller field (0x0302).
List<int> vidaCaller(String name) => _ascii(name, 14);

/// 3-byte music state (0x0304).
List<int> vidaMusicState({
  required bool playing,
  int volume = 6,
  int progressPercent = 0,
  bool sessionActive = true,
}) {
  final frame = List<int>.filled(3, 0);
  frame[0] = ((volume.clamp(0, 10)) << 3) | (playing ? 0 : 0x80);
  frame[1] = progressPercent.clamp(0, 100);
  frame[2] = sessionActive ? 1 : 0;
  return frame;
}

/// 28-byte song frame (0x0305): title 14 bytes, artist 14 bytes.
List<int> vidaSong(String title, String artist) {
  return [..._ascii(title, 14), ..._ascii(artist, 14)];
}

/// 4-byte subscription request for stats tag [tag]; period in ms (multiple of 100).
List<int> vidaStatsSubscribe(int tag, int periodMs, {bool enable = true}) {
  final period = (periodMs ~/ 100) * 100;
  return [tag & 0xFF, enable ? 1 : 0, 0x00, period & 0xFF];
}

List<int> vidaHeartbeatReply(List<int> notification) {
  final value = notification.length >= 2
      ? (notification[0] << 8) | notification[1]
      : 0;
  final reply = (value + 1) & 0xFFFF;
  return [(reply >> 8) & 0xFF, reply & 0xFF];
}

/// "Demotes" decoded stats values for unsupported/zero fields.
double? finiteOrNull(num? value) {
  if (value == null) return null;
  final d = value.toDouble();
  if (!d.isFinite || d.isNaN) return null;
  return d;
}

int barCount(int percent) => (percent / 20).floor().clamp(0, 4);

String bmsSummary(BatterySnapshot battery) {
  String p(double? v) => v == null ? '—' : '${v.toStringAsFixed(1)}%';
  return 'BMS total ${p(battery.total.soc)} · F ${p(battery.front.soc)} '
      '· R ${p(battery.rear.soc)} · ${math.max(0, battery.temperatureC ?? 0).toStringAsFixed(1)} °C';
}
