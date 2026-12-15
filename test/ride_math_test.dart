import 'package:flutter_test/flutter_test.dart';
import 'package:myscooty/logic/ride_math.dart';
import 'package:myscooty/models/models.dart';

Ride ride({
  required String id,
  required DateTime start,
  required double km,
  double? socStart,
  double? socEnd,
  RideMode? mode = RideMode.eco,
}) {
  final end = start.add(const Duration(minutes: 20));
  return Ride(
    id: id,
    start: start,
    end: end,
    distanceM: km * 1000,
    durationS: 1200,
    peakKmh: 42,
    avgKmh: km * 3,
    socStart: socStart,
    socEnd: socEnd,
    mode: mode,
    startPlace: 'Home',
    endPlace: 'Office',
    track: const [],
  );
}

void main() {
  group('haversine', () {
    test('is zero for the same point', () {
      expect(
        haversineM(const GeoPoint(12.9, 77.6), const GeoPoint(12.9, 77.6)),
        closeTo(0, 0.001),
      );
    });

    test('matches a known short distance', () {
      // ~111.2 m per 0.001 degrees of latitude.
      final metres = haversineM(
        const GeoPoint(12.9000, 77.6000),
        const GeoPoint(12.9010, 77.6000),
      );
      expect(metres, closeTo(111.2, 1));
    });
  });

  group('learnEfficiency', () {
    test('stays estimated without qualifying rides', () {
      final learned = learnEfficiency([
        ride(
          id: 'short',
          start: DateTime(2026, 1, 1),
          km: 2.4,
          socStart: 90,
          socEnd: 88,
        ),
        ride(
          id: 'tiny-use',
          start: DateTime(2026, 1, 2),
          km: 5,
          socStart: 90,
          socEnd: 89,
        ),
      ]);
      expect(learned.learned, isFalse);
      expect(learned.rides, 0);
      expect(learned.kmPerPercent, RangeModel.defaultKmPerPercent);
    });

    test('ignores older rides that did not record a mode', () {
      final learned = learnEfficiency([
        ride(
          id: 'old',
          start: DateTime(2026, 1, 1),
          km: 20,
          socStart: 90,
          socEnd: 80,
          mode: null,
        ),
      ]);
      expect(learned.learned, isFalse);
      expect(learned.kmPerPercent, RangeModel.defaultKmPerPercent);
    });

    test('learns from qualifying rides', () {
      final learned = learnEfficiency([
        ride(
          id: 'a',
          start: DateTime(2026, 1, 1),
          km: 7.2,
          socStart: 90,
          socEnd: 84,
        ),
      ]);
      expect(learned.learned, isTrue);
      expect(learned.rides, 1);
      // 7.2 km / 6 % = 1.2 km/%.
      expect(learned.kmPerPercent, closeTo(1.2, 0.0001));
    });

    test('clamps samples to the allowed band', () {
      final learned = learnEfficiency([
        ride(
          id: 'fast',
          start: DateTime(2026, 1, 1),
          km: 20,
          socStart: 90,
          socEnd: 85,
        ),
      ]);
      expect(learned.kmPerPercent, RangeModel.maxKmPerPercent);
    });

    test('applies an EWMA across rides', () {
      final learned = learnEfficiency([
        ride(
          id: 'a',
          start: DateTime(2026, 1, 1),
          km: 7.2,
          socStart: 90,
          socEnd: 84,
        ),
        ride(
          id: 'b',
          start: DateTime(2026, 1, 2),
          km: 8.4,
          socStart: 90,
          socEnd: 84,
        ),
      ]);
      // First 1.2, second 1.4 → 1.2 + 0.3 * 0.2 = 1.26.
      expect(learned.kmPerPercent, closeTo(1.26, 0.0001));
      expect(learned.rides, 2);
    });

    test('normalises faster modes to the Eco baseline', () {
      // 5.94 km for 10% in Sport is the same efficiency as 9.9 km for 10%
      // in Eco (99 km full charge).
      final learned = learnEfficiency([
        ride(
          id: 'sport',
          start: DateTime(2026, 1, 1),
          km: 5.94,
          socStart: 90,
          socEnd: 80,
          mode: RideMode.sport,
        ),
      ]);
      expect(
        learned.kmPerPercent,
        closeTo(RangeModel.defaultKmPerPercent, 0.01),
      );
    });
  });

  group('estimateRange', () {
    const efficiency = LearnedEfficiency(1.1, true, 3);

    test('uses the total pack first', () {
      const battery = BatterySnapshot(
        total: PackSnapshot(soc: 62),
        front: PackSnapshot(soc: 50),
        rear: PackSnapshot(soc: 40),
      );
      final estimate = estimateRange(battery, efficiency)!;
      expect(estimate.km, 68);
      expect(estimate.learned, isTrue);
      expect(estimate.estimated, isFalse);
    });

    test('averages the packs when the total is missing', () {
      const battery = BatterySnapshot(
        front: PackSnapshot(soc: 60),
        rear: PackSnapshot(soc: 40),
      );
      final estimate = estimateRange(battery, efficiency)!;
      expect(estimate.km, 55);
    });

    test('marks the estimate until efficiency is learned', () {
      const battery = BatterySnapshot(total: PackSnapshot(soc: 50));
      final estimate = estimateRange(
        battery,
        const LearnedEfficiency(RangeModel.defaultKmPerPercent, false, 0),
      )!;
      expect(estimate.estimated, isTrue);
      expect(estimate.km, 49);
    });

    test('returns null without a state of charge', () {
      expect(estimateRange(const BatterySnapshot(), efficiency), isNull);
    });

    test('scales range by ride mode top speed', () {
      const battery = BatterySnapshot(total: PackSnapshot(soc: 60));
      const base = LearnedEfficiency(1.0, true, 3);
      final eco = estimateRange(battery, base, mode: RideMode.eco)!;
      final ride = estimateRange(battery, base, mode: RideMode.ride)!;
      final sport = estimateRange(battery, base, mode: RideMode.sport)!;
      expect(eco.km, 60);
      expect(ride.km, 42);
      expect(sport.km, 36);
      expect(ride.mode, RideMode.ride);
      expect(ride.kmPerPercent, closeTo(70 / 99, 0.0001));
    });

    test('matches the scooter at full charge in every mode', () {
      const battery = BatterySnapshot(total: PackSnapshot(soc: 100));
      const base = LearnedEfficiency(RangeModel.defaultKmPerPercent, false, 0);
      expect(estimateRange(battery, base, mode: RideMode.eco)!.km, 99);
      expect(estimateRange(battery, base, mode: RideMode.ride)!.km, 70);
      expect(estimateRange(battery, base, mode: RideMode.sport)!.km, 60);
    });

    test('offers the same charge under every mode', () {
      const battery = BatterySnapshot(total: PackSnapshot(soc: 60));
      final eco = estimateRange(
        battery,
        const LearnedEfficiency(1.0, true, 3),
        mode: RideMode.eco,
      )!;
      expect(eco.kmFor(RideMode.eco, 60), 60);
      expect(eco.kmFor(RideMode.sport, 60), 36);
    });
  });

  group('rangeVerdict', () {
    test('is comfortable when there is plenty spare', () {
      final verdict = rangeVerdict(20, 40)!;
      expect(verdict.level, RangeLevel.ok);
      expect(verdict.label, '15 km spare');
      expect(verdict.spareWholeKm, 15);
    });

    test('is tight inside the reserve', () {
      final verdict = rangeVerdict(20, 26)!;
      expect(verdict.level, RangeLevel.tight);
      expect(verdict.spareWholeKm, 1);
    });

    test('is short when the trip cannot be finished', () {
      final verdict = rangeVerdict(30, 20)!;
      expect(verdict.level, RangeLevel.short);
      expect(verdict.shortWholeKm, 15);
      expect(verdict.label, 'Short by 15 km');
    });

    test('keeps the previous whole number within a kilometre', () {
      const previous = RangeVerdict(RangeLevel.ok, '8 km spare', 8, 0);
      final verdict = rangeVerdict(20, 32.4, previous: previous)!;
      expect(verdict.spareWholeKm, 8);
    });

    test('returns null when either side is unknown', () {
      expect(rangeVerdict(null, 40), isNull);
      expect(rangeVerdict(20, null), isNull);
    });
  });

  group('track bounds', () {
    test('returns null for an empty track', () {
      expect(TrackBounds.of(const []), isNull);
    });

    test('pads short tracks to a usable span', () {
      final bounds = TrackBounds.of(const [
        GeoPoint(12.9000, 77.6000),
        GeoPoint(12.9002, 77.6002),
      ])!;
      expect(bounds.maxLat - bounds.minLat, closeTo(0.0015, 0.0001));
      expect(bounds.maxLng - bounds.minLng, closeTo(0.0015, 0.0001));
    });
  });
}
