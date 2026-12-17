import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'home_screen.dart';
import 'insights_screen.dart';
import 'more_screen.dart';
import 'navigate_screen.dart';
import 'rides_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _tabs = [
    _Tab('Home', Icons.home_outlined, Icons.home_rounded),
    _Tab('Navigate', Icons.near_me_outlined, Icons.near_me_rounded),
    _Tab('Rides', Icons.route_outlined, Icons.route_rounded),
    _Tab('Insights', Icons.insights_outlined, Icons.insights_rounded),
    _Tab('More', Icons.grid_view_outlined, Icons.grid_view_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _index != 0) {
          setState(() => _index = 0);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: Column(
          children: [
            const _LocationBanner(),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: [
                  HomeScreen(
                    onOpenNavigate: () => setState(() => _index = 1),
                    onOpenRides: () => setState(() => _index = 2),
                    onOpenScooter: () => setState(() => _index = 4),
                  ),
                  const NavigateScreen(),
                  const RidesScreen(),
                  const InsightsScreen(),
                  const MoreScreen(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _FloatingNav(
          index: _index,
          tabs: _tabs,
          onSelected: (index) => setState(() => _index = index),
        ),
      ),
    );
  }
}

class _LocationBanner extends StatelessWidget {
  const _LocationBanner();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.locationReady || state.locationSetup == LocationSetup.checking) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
        child: AppCard(
          color: context.colors.primaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.location_off,
                size: 20,
                color: context.colors.onPrimaryContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  state.locationMessage,
                  style: context.text.labelMedium!.copyWith(
                    color: context.colors.onPrimaryContainer,
                  ),
                ),
              ),
              TextButton(
                onPressed: state.fixLocation,
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.onPrimaryContainer,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  state.locationSetup == LocationSetup.serviceOff
                      ? 'Turn on'
                      : 'Allow',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab {
  const _Tab(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _FloatingNav extends StatelessWidget {
  const _FloatingNav({
    required this.index,
    required this.tabs,
    required this.onSelected,
  });

  final int index;
  final List<_Tab> tabs;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: context.surfaces.nav,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: 0.09)
                : context.colors.outlineVariant.withValues(alpha: 0.9),
          ),
          boxShadow: [
            BoxShadow(
              color: context.surfaces.glow.withValues(
                alpha: dark ? 0.22 : 0.16,
              ),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.35 : 0.07),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: _NavItem(
                  tab: tabs[i],
                  selected: i == index,
                  onTap: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final _Tab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? context.surfaces.onAccent
        : context.colors.onSurfaceVariant.withValues(alpha: 0.9);
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? context.surfaces.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: context.surfaces.glow.withValues(alpha: 0.45),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(selected ? tab.activeIcon : tab.icon, size: 22, color: color),
            const SizedBox(height: 4),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall!.copyWith(
                fontSize: 10.5,
                height: 1,
                color: color,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
