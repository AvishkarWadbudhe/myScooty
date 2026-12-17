import 'package:flutter_test/flutter_test.dart';
import 'package:myscooty/models/models.dart';
import 'package:myscooty/services/nav_bridge.dart';
import 'package:myscooty/services/vida_protocol.dart';

/// Builds a valid 26-byte tag-1 BMS frame with the given percentages.
List<int> bmsFrame({
  int totalHealth = 9900,
  int totalSoc = 5800,
  int tempC = 30,
  int status = 4,
  int frontSoc = 5700,
  int rearSoc = 5900,
  int frontStatus = 4,
  int rearStatus = 0,
}) {
  final bytes = List<int>.filled(26, 0);
  bytes[0] = 1;
  // Total: health @1, soc @3, temperature @5, status nibble @8.
  final totalHealthRaw = totalHealth;
  bytes[1] = totalHealthRaw >> 8;
  bytes[2] = totalHealthRaw & 0xFF;
  bytes[3] = totalSoc >> 8;
  bytes[4] = totalSoc & 0xFF;
  final tempRaw = ((tempC + 40) * 100).round();
  bytes[5] = tempRaw >> 8;
  bytes[6] = tempRaw & 0xFF;
  bytes[8] = status;
  bytes[9] = (frontStatus << 4) | rearStatus;
  _writePack(bytes, 10, frontSoc);
  _writePack(bytes, 18, rearSoc);
  return bytes;
}

void _writePack(List<int> bytes, int base, int soc) {
  // Health @base, soc @base+2, energy @base+4, temperature @base+6.
  bytes[base] = 9900 >> 8;
  bytes[base + 1] = 9900 & 0xFF;
  bytes[base + 2] = soc >> 8;
  bytes[base + 3] = soc & 0xFF;
  bytes[base + 4] = 0xC8; // 2.00
  bytes[base + 5] = 0x00;
  final tempRaw = ((28 + 40) * 100).round();
  bytes[base + 6] = tempRaw >> 8;
  bytes[base + 7] = tempRaw & 0xFF;
}

void main() {
  group('decodeVidaBms', () {
    test('reads percentages, temperature and status', () {
      final frame = decodeVidaBms(bmsFrame())!;
      expect(frame.total.soc, closeTo(58, 0.001));
      expect(frame.total.health, closeTo(99, 0.001));
      expect(frame.total.temperatureC, closeTo(30, 0.001));
      expect(frame.front.soc, closeTo(57, 0.001));
      expect(frame.rear.soc, closeTo(59, 0.001));
      expect(frame.front.status, 4);
      expect(frame.rear.status, 0);
      expect(frame.charging, isFalse);
    });

    test('detects charging from either pack', () {
      final frame = decodeVidaBms(
        bmsFrame(status: 0, frontStatus: 0, rearStatus: 1),
      )!;
      expect(frame.charging, isTrue);
    });

    test('status 3 is transient, not charging', () {
      final frame = decodeVidaBms(
        bmsFrame(status: 3, frontStatus: 3, rearStatus: 3),
      )!;
      expect(frame.total.status, 3);
      expect(frame.charging, isFalse);
    });

    test('decodes a real BMS frame without claiming charging', () {
      // Captured on 2026-12-14 while the scooter was being ridden. Status
      // nibbles 4 and 0xE are drive/transient, not a charger being connected.
      final bytes = <int>[
        0x01,
        0x26,
        0xBF,
        0x1F,
        0x97,
        0x1A,
        0x0E,
        0x1D,
        0x54,
        0x44,
        0x26,
        0xBD,
        0x1F,
        0x99,
        0x1C,
        0x9A,
        0x1A,
        0x0E,
        0x26,
        0xC1,
        0x1F,
        0x96,
        0x1C,
        0x97,
        0x1A,
        0x04,
      ];
      final frame = decodeVidaBms(bytes)!;
      expect(frame.total.soc, closeTo(80.87, 0.01));
      expect(frame.total.status, 4);
      expect(frame.charging, isFalse);
    });

    test('rejects frames with the wrong tag or length', () {
      expect(decodeVidaBms(const [2, 0, 0]), isNull);
      expect(decodeVidaBms(List<int>.filled(25, 0)), isNull);
    });

    test('ignores zero and placeholder temperatures', () {
      final bytes = bmsFrame();
      bytes[5] = 0;
      bytes[6] = 0;
      final frame = decodeVidaBms(bytes)!;
      expect(frame.total.temperatureC, isNull);
    });
  });

  group('batteryFromFrame', () {
    test('copies the frame into a snapshot', () {
      final now = DateTime(2026, 5, 1, 9);
      final battery = batteryFromFrame(decodeVidaBms(bmsFrame())!, now);
      expect(battery.fresh, isTrue);
      expect(battery.soc, closeTo(58, 0.001));
      expect(battery.front.soc, closeTo(57, 0.001));
      expect(battery.total.updatedAt, now.millisecondsSinceEpoch);
    });
  });

  group('decodeVidaVehicleState', () {
    test('reads ignition, immobiliser and speed limit', () {
      final status = decodeVidaVehicleState(const [0x80, 0, 0, 0, 25]);
      expect(status.ignitionOn, isTrue);
      expect(status.immobilised, isFalse);
      expect(status.speedLimitKmh, 25);
    });

    test('reads the ride mode nibble', () {
      final status = decodeVidaVehicleState(const [0, 0, 0x20, 0, 70]);
      expect(status.rideModeCode, 2);
      expect(RideMode.fromRaw(status.rideModeCode), RideMode.sport);
      expect(RideMode.fromSpeedLimit(status.speedLimitKmh), RideMode.ride);
    });

    test('handles short frames', () {
      final status = decodeVidaVehicleState(const [0x40, 0, 0, 0, 0]);
      expect(status.ignitionOn, isFalse);
      expect(status.immobilised, isTrue);
      expect(status.speedLimitKmh, isNull);
    });
  });

  group('communication log', () {
    test('labels known GATT UUIDs', () {
      expect(
        VidaUuids.label(VidaUuids.phoneHeartbeat),
        'phoneHeartbeat (0x0103)',
      );
      expect(VidaUuids.label(VidaUuids.serviceInfo), 'serviceInfo');
    });

    test('formats raw frames with hex and printable text', () {
      final frame = BleFrame(
        at: DateTime(2026, 12, 14, 9, 30, 15, 123),
        direction: BleFrameDirection.tx,
        label: 'caller (0x0302)',
        bytes: const [0x54, 0x65, 0x73, 0x74],
        detail: 'manual action',
      );
      final line = frame.format('HMC_123');
      expect(line, contains('→ caller (0x0302)'));
      expect(line, contains('device: HMC_123'));
      expect(line, contains('hex: 54 65 73 74'));
      expect(line, contains('txt: Test'));
      expect(line, contains('manual action'));
    });
  });

  group('NavBridge.parse', () {
    test('parses a Google Maps turn notification', () {
      final preview = NavBridge.parse(const {
        'active': true,
        'title': 'Turn right onto MG Road',
        'text': 'In 300 m',
        'subText': '1.4 km · 4 min · 12:42',
      });
      expect(preview.active, isTrue);
      expect(preview.maneuver, Maneuver.right);
      expect(preview.distanceM, 300);
      expect(preview.road, 'MG Road');
      expect(preview.remainingM, 1400);
      expect(preview.remainingMin, 4);
    });

    test('parses arrival instructions', () {
      final preview = NavBridge.parse(const {
        'active': true,
        'title': 'Arrive at destination',
        'text': 'In 50 m',
        'subText': '0.1 km · 1 min · 12:40',
      });
      expect(preview.maneuver, Maneuver.destination);
      expect(preview.road, isNull);
    });

    test('clears when navigation ends', () {
      final preview = NavBridge.parse(const {'active': false});
      expect(preview.active, isFalse);
    });

    test('reads music and call cues from the unified notification stream', () {
      final media = NavBridge.parseEvent(const {
        'type': 'media',
        'active': true,
        'title': 'Test song',
        'text': 'myscooty',
        'playing': true,
        'positionMs': 12000,
        'durationMs': 180000,
        'postedAt': 1765738269815,
      });
      expect(media.kind, PhoneEventKind.media);
      final shown = NavBridge.parseMedia(media);
      expect(shown.title, 'Test song');
      expect(shown.artist, 'myscooty');
      expect(shown.playing, isTrue);

      final call = NavBridge.parseEvent(const {
        'type': 'call',
        'active': true,
        'phase': 'ringing',
        'name': 'Test call',
      });
      expect(call.kind, PhoneEventKind.call);
      final ringing = NavBridge.parseCall(call);
      expect(ringing.phase, CallPhase.ringing);
      expect(ringing.name, 'Test call');
    });

    test('summarises raw stats tags for the communication log', () {
      final bms = VidaStatsTags.summary(1, bmsFrame());
      expect(bms, contains('BMS'));
      expect(bms, contains('58.0%'));
      expect(
        VidaStatsTags.summary(7, List<int>.filled(20, 0)),
        'GNSS · 20 bytes',
      );
      expect(VidaStatsTags.summary(99, const [99]), 'Tag 99 · 1 bytes');
    });
  });

  group('VIDA VX2 Go 3.4 profile and decoders', () {
    test('labels the encrypted command service and never accesses it', () {
      expect(VidaUuids.label(VidaUuids.serviceCommands), 'serviceCommands');
      expect(VidaUuids.label(VidaUuids.commandWrite), 'commandWrite (0x0201)');
      expect(
        VidaUuids.label(VidaUuids.commandNotify),
        'commandNotify (0x0202)',
      );
      expect(
        VidaUuids.label(VidaUuids.commandIndicate),
        'commandIndicate (0x0203)',
      );
      expect(
        VidaGattProfile.isForbiddenService(VidaUuids.serviceCommands),
        isTrue,
      );
      expect(VidaGattProfile.isNeverAccess(VidaUuids.commandWrite), isTrue);
      expect(VidaGattProfile.isNeverAccess(VidaUuids.statsFrames), isFalse);
    });

    test('lists observed GATT profile services and characteristics', () {
      final info = VidaGattProfile.services.firstWhere(
        (s) => s.uuid == VidaUuids.serviceInfo,
      );
      expect(info.characteristics.map((c) => c.shortHex), [
        '0101',
        '0102',
        '0103',
        '0104',
        '0105',
      ]);
      final stats = VidaGattProfile.services.firstWhere(
        (s) => s.uuid == VidaUuids.serviceStats,
      );
      expect(stats.characteristics.map((c) => c.shortHex), ['0401', '0402']);
      final profile = VidaGattProfile.services;
      expect(profile.length, 4);
    });

    test('documents the reference stats tag list without tag 12', () {
      expect(VidaStatsTags.all, containsAll([1, 2, 3, 10, 11, 13]));
      expect(VidaStatsTags.all, isNot(contains(12)));
      expect(VidaStatsTags.label(13), 'Status');
      expect(vidaStatsSubscribe(1, 200), [0x01, 0x01, 0x00, 0xC8]);
      expect(vidaStatsSubscribe(1, 200), vidaBmsSubscription);
    });

    test('decodes charge time, status flags and pack temperatures', () {
      const bytes = [
        0x01,
        0x26,
        0xBF,
        0x1F,
        0x66,
        0x1A,
        0x18,
        0x1D,
        0x50,
        0x22,
        0x26,
        0xBD,
        0x1F,
        0x6A,
        0x1C,
        0x5B,
        0x1A,
        0x18,
        0x26,
        0xC1,
        0x1F,
        0x63,
        0x1C,
        0x51,
        0x1A,
        0x0E,
        0x00,
        0x00,
        0x00,
        0x00,
      ];
      final frame = decodeVidaBms(bytes)!;
      expect(frame.total.health, closeTo(99.19, 0.001));
      expect(frame.total.soc, closeTo(80.38, 0.001));
      expect(frame.total.temperatureC, closeTo(26.80, 0.001));
      expect(frame.total.status, 0);
      expect(frame.chargeTimeRaw, 469);
      expect(frame.front.soc, closeTo(80.42, 0.001));
      expect(frame.rear.soc, closeTo(80.35, 0.001));
      expect(frame.front.status, 2);
      expect(frame.rear.status, 2);
      expect(frame.charging, isFalse);
    });

    test('decodes the captured 26-byte drive frame vector', () {
      const bytes = [
        0x01,
        0x26,
        0xBF,
        0x1F,
        0x97,
        0x1A,
        0x0E,
        0x1D,
        0x54,
        0x44,
        0x26,
        0xBD,
        0x1F,
        0x99,
        0x1C,
        0x9A,
        0x1A,
        0x0E,
        0x26,
        0xC1,
        0x1F,
        0x96,
        0x1C,
        0x97,
        0x1A,
        0x04,
      ];
      final frame = decodeVidaBms(bytes)!;
      expect(frame.total.soc, closeTo(80.87, 0.001));
      expect(frame.bmsStatus, 4);
      expect(frame.chargeTimeRaw, 469);
      expect(frame.front.status, 4);
      expect(frame.rear.status, 4);
      expect(frame.front.temperatureC, closeTo(26.70, 0.001));
      expect(frame.rear.temperatureC, closeTo(26.60, 0.001));
      expect(frame.front.energy, closeTo(73.22, 0.001));
      expect(frame.charging, isFalse);
    });

    test('wraps known and unknown stats frames safely', () {
      final bms = decodeVidaStatsFrame(bmsFrame())!;
      expect(bms.tag, 1);
      expect(bms.bms, isNotNull);
      expect(bms.confidence, VidaConfidence.reference);

      final unknown = decodeVidaStatsFrame(const [7, 0xAA, 0xBB])!;
      expect(unknown.tag, 7);
      expect(unknown.bms, isNull);
      expect(unknown.confidence, VidaConfidence.unconfirmed);
      expect(unknown.payload, [7, 0xAA, 0xBB]);
      expect(decodeVidaStatsFrame(const []), isNull);
    });

    test('decodes TCU info and never exposes IMEI or VIN in summary', () {
      final bytes = List<int>.filled(53, 0);
      void put(int start, String text) {
        for (var i = 0; i < text.length; i++) {
          bytes[start + i] = text.codeUnitAt(i);
        }
      }

      put(0, '123456789012345');
      put(15, 'VIN12345678901234');
      put(32, '1.2');
      put(36, '3.4');
      put(39, 'A');
      put(40, 'PART-001');
      final info = decodeVidaTcuInfo(bytes);
      expect(info.imei, '123456789012345');
      expect(info.vin, 'VIN12345678901234');
      expect(info.firmware, '1.2');
      expect(info.protocolVersion, '3.4');
      expect(info.hardwareVersion, 'A');
      expect(info.partNumber, 'PART-001');
      final summary = info.summary();
      expect(summary['Firmware'], '1.2');
      expect(summary['Protocol'], '3.4');
      expect(summary['Hardware'], 'A');
      expect(summary['Part number'], 'PART-001');
      expect(summary.values.join(), isNot(contains('123456789012345')));
      expect(summary.values.join(), isNot(contains('VIN12345678901234')));
    });

    test('decodes regeneration and acceleration nibbles from 0x0105', () {
      final status = decodeVidaVehicleState(const [0x80, 0, 0x20, 0x75, 25, 0]);
      expect(status.rideModeCode, 2);
      expect(status.regenerationLevel, 7);
      expect(status.accelerationLevel, 5);
      expect(status.speedLimitKmh, 25);
    });

    test('telemetry keeps unknown values null and marks stale snapshots', () {
      final now = DateTime(2026, 12, 16, 21, 45);
      const unknown = VidaTelemetry();
      expect(unknown.batteryChargePercent, isNull);
      expect(unknown.batteryVoltageV, isNull);
      expect(unknown.batteryCurrentA, isNull);
      expect(unknown.isStale(now), isTrue);

      final fresh = VidaTelemetry(
        lastUpdated: now.subtract(const Duration(seconds: 2)),
        batteryChargePercent: 80.5,
        source: VidaTelemetrySource.ecuReported,
        confidence: VidaConfidence.reference,
      );
      expect(fresh.isStale(now), isFalse);
      expect(fresh.isStale(now.add(const Duration(seconds: 4))), isTrue);
      expect(fresh.source, VidaTelemetrySource.ecuReported);
      expect(fresh.confidence, VidaConfidence.reference);
    });
  });
}
