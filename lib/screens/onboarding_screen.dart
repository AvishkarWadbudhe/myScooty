import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'pair_scooter_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _pages = [
    _Page(
      icon: Icons.electric_scooter,
      title: 'Your Vida,\nat a glance',
      body:
          'Range, both packs and the live link to your scooter, in one calm '
          'place. No menus to dig through.',
      accent: _Accent.gauge,
    ),
    _Page(
      icon: Icons.navigation,
      title: 'Directions on\nthe cluster',
      body:
          'MyScooty mirrors Google Maps turns, calls and music to the scooter '
          'display, so you can keep your eyes up.',
      accent: _Accent.nav,
    ),
    _Page(
      icon: Icons.route,
      title: 'Every ride,\nremembered',
      body:
          'Trips, charging and battery health stay on this phone. Nothing '
          'is uploaded, ever.',
      accent: _Accent.ride,
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.surfaces.canvas,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                Row(
                  children: [
                    const BrandMark(size: 40),
                    const SizedBox(width: 10),
                    Text(
                      'MyScooty',
                      style: context.text.titleLarge!.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const Spacer(),
                    TextButton(onPressed: _finish, child: const Text('Skip')),
                  ],
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _pages.length,
                    onPageChanged: (index) => setState(() => _page = index),
                    itemBuilder: (context, index) => _pages[index],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_pages.length, (index) {
                    final selected = index == _page;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: selected ? 26 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: selected
                            ? context.surfaces.accent
                            : context.colors.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  onPressed: () => _controller.nextPage(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                  ),
                  label: _page == _pages.length - 1 ? 'Start riding' : 'Next',
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _pair,
                    child: const Text('Pair my scooter'),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Not affiliated with Hero MotoCorp or Vida',
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pair() async {
    final state = AppScope.read(context);
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PairScooterScreen()));
    if (state.onboardingDone && mounted) {
      // The root switches to the shell automatically.
    }
  }

  void _finish() {
    AppScope.read(context).completeOnboarding();
  }
}

enum _Accent { gauge, nav, ride }

class _Page extends StatelessWidget {
  const _Page({
    required this.icon,
    required this.title,
    required this.body,
    required this.accent,
  });

  final IconData icon;
  final String title;
  final String body;
  final _Accent accent;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final artHeight = (constraints.maxHeight * 0.5).clamp(190.0, 330.0);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: (constraints.maxHeight * 0.06).clamp(8.0, 34.0)),
              Container(
                height: artHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  color: Color.alphaBlend(
                    context.surfaces.accent.withValues(alpha: 0.14),
                    context.semantic.panel,
                  ),
                  border: Border.all(
                    color: context.surfaces.accent.withValues(alpha: 0.22),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: context.surfaces.glow.withValues(alpha: 0.18),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: _Art(accent: accent, icon: icon),
              ),
              const SizedBox(height: 26),
              Text(
                title,
                style: context.text.headlineLarge!.copyWith(
                  fontSize: 34,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                body,
                style: context.text.bodyLarge!.copyWith(
                  color: context.colors.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Art extends StatelessWidget {
  const _Art({required this.accent, required this.icon});

  final _Accent accent;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ink = context.semantic.panelInk;
    final brand = context.surfaces.accent;
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _ArtPainter(
              accent: accent,
              grid: ink.withValues(alpha: 0.06),
              glow: context.colors.primary.withValues(alpha: 0.10),
              brand: brand,
            ),
          ),
          Center(
            child: Container(
              width: 116,
              height: 116,
              decoration: BoxDecoration(
                color: context.surfaces.accent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: context.surfaces.glow.withValues(alpha: 0.65),
                    blurRadius: 30,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Icon(icon, size: 54, color: context.surfaces.onAccent),
            ),
          ),
          Positioned(
            left: 18,
            top: 18,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: brand,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    accent == _Accent.ride ? 'TRIP SAVED' : 'LIVE',
                    style: context.text.labelSmall!.copyWith(
                      color: ink.withValues(alpha: 0.75),
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (accent == _Accent.gauge)
            Positioned(
              left: 24,
              bottom: 22,
              child: _ArtStat(
                label: 'RANGE',
                value: '72',
                unit: 'km',
                color: ink,
              ),
            ),
          if (accent == _Accent.nav)
            Positioned(
              right: 22,
              bottom: 22,
              child: _ArtStat(
                label: 'NEXT',
                value: '320',
                unit: 'm',
                color: ink,
              ),
            ),
          if (accent == _Accent.ride)
            Positioned(
              left: 24,
              right: 24,
              bottom: 24,
              child: Row(
                children: [
                  _ArtStat(
                    label: 'DISTANCE',
                    value: '6.4',
                    unit: 'km',
                    color: ink,
                  ),
                  const Spacer(),
                  _ArtStat(label: 'USED', value: '5.7', unit: '%', color: ink),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ArtStat extends StatelessWidget {
  const _ArtStat({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: context.text.labelSmall!.copyWith(
            color: color.withValues(alpha: 0.45),
            letterSpacing: 1,
          ),
        ),
        ValueUnit(
          value: value,
          unit: unit,
          valueStyle: context.text.headlineMedium!.copyWith(
            color: color,
            fontSize: 26,
          ),
          unitStyle: context.text.labelMedium!.copyWith(
            color: color.withValues(alpha: 0.55),
          ),
        ),
      ],
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter({
    required this.accent,
    required this.grid,
    required this.glow,
    required this.brand,
  });

  final _Accent accent;
  final Color grid;
  final Color glow;
  final Color brand;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // Concentric glow rings.
    for (var i = 3; i >= 1; i--) {
      canvas.drawCircle(
        center,
        size.shortestSide * (0.3 + i * 0.09),
        Paint()..color = glow.withValues(alpha: glow.a * 0.5 / i),
      );
    }
    final paint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 1; i < 6; i++) {
      final x = size.width * i / 6;
      final y = size.height * i / 6;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    if (accent == _Accent.gauge) {
      final rect = Rect.fromCircle(
        center: center,
        radius: size.shortestSide * 0.34,
      );
      canvas.drawArc(
        rect,
        -2.4,
        4.2,
        false,
        Paint()
          ..color = brand.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round,
      );
    }
    if (accent == _Accent.ride) {
      final path = Path()
        ..moveTo(size.width * 0.15, size.height * 0.7)
        ..cubicTo(
          size.width * 0.3,
          size.height * 0.55,
          size.width * 0.42,
          size.height * 0.78,
          size.width * 0.55,
          size.height * 0.6,
        )
        ..cubicTo(
          size.width * 0.68,
          size.height * 0.42,
          size.width * 0.78,
          size.height * 0.55,
          size.width * 0.88,
          size.height * 0.4,
        );
      canvas.drawPath(
        path,
        Paint()
          ..color = brand.withValues(alpha: 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.accent != accent || old.brand != brand;
}
