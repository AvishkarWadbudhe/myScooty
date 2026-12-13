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
}
