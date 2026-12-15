import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:myscooty/models/models.dart';
import 'package:myscooty/services/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('appearance choices round-trip through storage', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await Storage.open();

    expect(storage.themeMode, AppThemeMode.system);
    expect(storage.accentTheme, AccentTheme.ember);
    expect(storage.gradients, isTrue);

    await storage.setThemeMode(AppThemeMode.dark);
    await storage.setAccentTheme(AccentTheme.aurora);
    await storage.setGradients(false);

    expect(storage.themeMode, AppThemeMode.dark);
    expect(storage.accentTheme, AccentTheme.aurora);
    expect(storage.gradients, isFalse);
  });

  test('ride mode override and odometer base persist', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await Storage.open();

    expect(storage.rideModeOverride, isNull);
    expect(storage.odometerBaseKm, 0);
    expect(storage.odometerBaseAt, isNull);

    await storage.setRideModeOverride(RideMode.sport.name);
    final at = DateTime(2026, 12, 13, 9, 30);
    await storage.setOdometerBase(4210.5, at);

    expect(storage.rideModeOverride, RideMode.sport.name);
    expect(storage.odometerBaseKm, 4210.5);
    expect(storage.odometerBaseAt, at.millisecondsSinceEpoch);

    await storage.setRideModeOverride(null);
    expect(storage.rideModeOverride, isNull);
  });

  test(
    'backup round-trips history and never includes the scooter PIN',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final storage = await Storage.open();
      final start = DateTime(2026, 12, 14, 18);
      final ride = Ride(
        id: 'ride-1',
        start: start,
        end: start.add(const Duration(minutes: 12)),
        distanceM: 3400,
        durationS: 720,
        peakKmh: 42,
        avgKmh: 17,
        startPlace: 'Home',
        endPlace: 'Parked',
        track: const [GeoPoint(19.1, 72.9), GeoPoint(19.11, 72.91)],
        speeds: const [12, 24],
        mode: RideMode.ride,
      );
      await storage.setScooters([
        const SavedScooter(
          id: '00:80:E1:2A:26:B3',
          name: 'Vida',
          bleName: 'HMC_123',
          pin: '1234',
        ),
      ]);
      await storage.setRides([ride]);
      await storage.setChargingSessions([
        ChargingSession(
          start: start,
          end: start.add(const Duration(hours: 2)),
          socStart: 40,
          socEnd: 80,
          percentPerHour: 20,
        ),
      ]);
      await storage.setParkedSpot(
        ParkedSpot(
          lat: 19.11,
          lng: 72.91,
          accuracyM: 8,
          time: start,
          place: 'Parked',
        ),
      );

      final backup = storage.exportBackupJson();
      expect(backup, isNot(contains('1234')));
      final decoded = jsonDecode(backup) as Map<String, Object?>;
      expect(decoded['format'], Storage.backupFormat);
      expect(decoded['version'], Storage.backupVersion);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final restored = await Storage.open();
      await restored.importBackupJson(backup);
      expect(restored.rides.single.id, ride.id);
      expect(restored.rides.single.mode, RideMode.ride);
      expect(restored.rides.single.track.length, 2);
      expect(restored.chargingSessions.single.socEnd, 80);
      expect(restored.parkedSpot?.place, 'Parked');
      expect(restored.scooters.single.pin, isNull);
    },
  );

  test('rejects a file that is not a MyScooty backup', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await Storage.open();
    expect(
      () => storage.importBackupJson('{"format":"other","version":1}'),
      throwsFormatException,
    );
  });
}
