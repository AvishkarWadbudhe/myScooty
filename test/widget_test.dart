import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:myscooty/main.dart';
import 'package:myscooty/models/models.dart';
import 'package:myscooty/state/app_state.dart';

void main() {
  testWidgets('onboarding leads into the app', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final state = await AppState.create();
    addTearDown(state.dispose);

    await tester.pumpWidget(MyScootyApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('Your Vida,\nat a glance'), findsOneWidget);
    expect(
      find.textContaining('Not affiliated with Hero MotoCorp'),
      findsOneWidget,
    );

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(state.onboardingDone, isTrue);
  });

  testWidgets('every tab renders', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final state = await AppState.create();
    addTearDown(state.dispose);

    await state.completeOnboarding();

    await tester.pumpWidget(MyScootyApp(state: state));
    await tester.pumpAndSettle();

    // Home.
    expect(find.text('Home'), findsOneWidget);

    for (final tab in const ['Navigate', 'Rides', 'Insights', 'More']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }

    // Back to Home from the More tab.
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsWidgets);
  });

  testWidgets('theme choices reach MaterialApp', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final state = await AppState.create();
    addTearDown(state.dispose);
    await state.completeOnboarding();
    await state.setThemeMode(AppThemeMode.dark);
    await state.setAccentTheme(AccentTheme.ocean);

    await tester.pumpWidget(MyScootyApp(state: state));
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(state.accentTheme, AccentTheme.ocean);
    expect(app.darkTheme, isNotNull);
  });

  testWidgets('odometer starts from the calibrated base', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final state = await AppState.create();
    addTearDown(state.dispose);

    expect(state.odometerIsRecorded, isTrue);
    expect(state.odometerKm, 0);

    await state.calibrateOdometer(1234);
    expect(state.odometerKm, 1234);
  });
}
