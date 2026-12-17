import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/app_shell.dart';
import 'screens/onboarding_screen.dart';
import 'models/models.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final state = await AppState.create();
  runApp(MyScootyApp(state: state));
}

class MyScootyApp extends StatefulWidget {
  const MyScootyApp({super.key, required this.state});

  final AppState state;

  @override
  State<MyScootyApp> createState() => _MyScootyAppState();
}

class _MyScootyAppState extends State<MyScootyApp> {
  AccentTheme? _accent;
  ThemeData? _light;
  ThemeData? _dark;

  void _ensureThemes() {
    final state = widget.state;
    if (_accent == state.accentTheme && _light != null) {
      return;
    }
    _accent = state.accentTheme;
    final palette = paletteFor(state.accentTheme);
    _light = buildAppTheme(
      ColorScheme.fromSeed(
        seedColor: palette.seed,
        brightness: Brightness.light,
      ),
      palette: palette,
    );
    _dark = buildAppTheme(
      ColorScheme.fromSeed(
        seedColor: palette.seed,
        brightness: Brightness.dark,
      ),
      palette: palette,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        _ensureThemes();
        final state = widget.state;

        return AppScope(
          state: state,
          child: MaterialApp(
            title: 'MyScooty',
            debugShowCheckedModeBanner: false,
            theme: _light,
            darkTheme: _dark,
            themeMode: switch (state.themeMode) {
              AppThemeMode.system => ThemeMode.system,
              AppThemeMode.light => ThemeMode.light,
              AppThemeMode.dark => ThemeMode.dark,
            },
            themeAnimationDuration: const Duration(milliseconds: 350),
            themeAnimationCurve: Curves.easeOutCubic,
            builder: (context, child) {
              final theme = Theme.of(context);
              final isDark = theme.brightness == Brightness.dark;
              final barStyle = SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: isDark
                    ? Brightness.light
                    : Brightness.dark,
                statusBarBrightness: isDark
                    ? Brightness.dark
                    : Brightness.light,
                systemNavigationBarColor: theme.colorScheme.surface,
                systemNavigationBarIconBrightness: isDark
                    ? Brightness.light
                    : Brightness.dark,
                systemNavigationBarDividerColor: Colors.transparent,
              );
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: barStyle,
                child: MediaQuery.withClampedTextScaling(
                  minScaleFactor: 0.9,
                  maxScaleFactor: 1.5,
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
            home: const _RootGate(),
          ),
        );
      },
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.onboardingDone) {
      return const OnboardingScreen();
    }
    return const AppShell();
  }
}
