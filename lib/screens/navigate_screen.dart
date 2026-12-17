import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../widgets/banners.dart';
import '../widgets/common.dart';

class NavigateScreen extends StatelessWidget {
  const NavigateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final nav = state.nav;
    final verdict = rangeVerdict((nav.remainingM ?? 0) / 1000, state.range?.km);

    return AppScreen(
      title: 'Navigate',
      subtitle: nav.active
          ? 'Mirrored to the scooter display'
          : 'Turn-by-turn from Google Maps',
      children: [
        if (state.call.inCall) ...[
          const CallBanner(),
          const Gap(AppSpacing.gap),
        ],
        if (nav.active)
          _DirectionsHero(nav: nav, verdict: verdict)
        else
          const _DirectionsEmpty(),
        const Gap(AppSpacing.gap),
        _ClusterPreview(nav: nav),
        const Gap(AppSpacing.section),
        SectionHeader(
          'Route',
          trailing: nav.active && nav.remainingMin != null
              ? Text(
                  '${nav.remainingMin} min · ${nav.arrival == null ? '' : Fmt.clock(nav.arrival!)}',
                  style: context.text.labelMedium!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                )
              : null,
        ),
        _RouteListEmpty(nav: nav),
        const Gap(AppSpacing.section),
        SectionHeader('Scooter display'),
        ListGroup(
          children: [
            ListRow(
              title: 'Notification access',
              supporting: state.notificationAccess
                  ? 'Allowed · reading Google Maps directions'
                  : 'Needed to mirror Google Maps directions',
              icon: state.notificationAccess
                  ? Icons.notifications_active
                  : Icons.notifications_off,
              iconBackground: state.notificationAccess
                  ? context.colors.primaryContainer
                  : context.colors.surfaceContainerHigh,
              iconColor: state.notificationAccess
                  ? context.colors.onPrimaryContainer
                  : context.colors.onSurfaceVariant,
              trailing: state.notificationAccess
                  ? Icon(Icons.check, color: context.colors.primary)
                  : const Icon(Icons.chevron_right),
              onTap: state.notificationAccess
                  ? null
                  : () async {
                      await state.openNotificationAccessSettings();
                      await Future<void>.delayed(const Duration(seconds: 1));
                      await state.refreshNotificationAccess();
                    },
            ),
            ListRow(
              title: 'Open Google Maps',
              supporting: 'Start a route, then return here',
              icon: Icons.map,
              onTap: () => _openMaps(),
            ),
            ListRow(
              title: 'Handlebar buttons',
              supporting: 'Answer calls, skip tracks and mute',
              icon: Icons.settings_remote,
              trailingText: state.isEnabled(Feature.handlebar) ? 'On' : 'Off',
            ),
          ],
        ),
        const Gap(AppSpacing.gap),
        Text(
          'Directions are read from the Google Maps notification. MyScooty never '
          'records your route history from navigation.',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant.withValues(alpha: 0.75),
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Future<void> _openMaps() async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&travelmode=driving',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class _DirectionsHero extends StatelessWidget {
  const _DirectionsHero({required this.nav, required this.verdict});

  final NavPreview nav;
  final RangeVerdict? verdict;

  @override
  Widget build(BuildContext context) {
    final distance = nav.distanceM == null
        ? Fmt.none
        : Fmt.distance(nav.distanceM!);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.surfaces.accentSoft,
        borderRadius: BorderRadius.circular(AppShapes.card),
        border: Border.all(
          color: context.colors.primary.withValues(alpha: 0.30),
        ),
        boxShadow: [
          BoxShadow(
            color: context.surfaces.glow.withValues(alpha: 0.20),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: context.surfaces.accent,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: context.surfaces.glow.withValues(alpha: 0.50),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Icon(
                  maneuverIcon(nav.maneuver),
                  size: 44,
                  color: context.surfaces.onAccent,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          distance.split(' ').first,
                          style: emphasized(
                            context.text.displaySmall!.copyWith(
                              color: context.colors.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          distance.split(' ').last,
                          style: context.text.titleMedium!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      maneuverLabel(nav.maneuver),
                      style: context.text.titleLarge!.copyWith(
                        color: context.colors.onSurface,
                      ),
                    ),
                    if (nav.road != null && nav.road!.isNotEmpty)
                      Text(
                        'onto ${nav.road}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium!.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (nav.remainingMin != null)
                _HeroChip(
                  icon: Icons.schedule,
                  label: '${nav.remainingMin} min',
                ),
              if (nav.remainingM != null)
                _HeroChip(
                  icon: Icons.straighten,
                  label: Fmt.distance(nav.remainingM!),
                ),
              if (nav.arrival != null)
                _HeroChip(
                  icon: Icons.flag,
                  label: 'arrive ${Fmt.clock(nav.arrival!)}',
                ),
              if (verdict != null) RangeVerdictChip(verdict: verdict),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(
                Icons.two_wheeler,
                size: 16,
                color: context.colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Live on your cluster',
                  style: context.text.labelMedium!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              TonalButton(
                label: 'Open Maps',
                icon: Icons.open_in_new,
                dense: true,
                onPressed: () async {
                  final uri = Uri.parse(
                    'https://www.google.com/maps/dir/?api=1&travelmode=driving',
                  );
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(AppShapes.chip),
        border: Border.all(
          color: context.colors.onSurface.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: context.colors.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: context.text.labelMedium!.copyWith(
              color: context.colors.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectionsEmpty extends StatelessWidget {
  const _DirectionsEmpty();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconCircle(
            icon: Icons.navigation,
            size: 52,
            iconSize: 26,
            background: context.colors.primaryContainer,
            color: context.colors.onPrimaryContainer,
          ),
          const SizedBox(height: 16),
          Text('Directions, at a glance', style: context.text.titleLarge),
          const SizedBox(height: 6),
          Text(
            'Start a route in Google Maps. MyScooty reads the next turn from the '
            'notification and mirrors it to your scooter display — no need to '
            'look down.',
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          if (!state.notificationAccess)
            FilledButton.icon(
              onPressed: () async {
                await state.openNotificationAccessSettings();
              },
              icon: const Icon(Icons.notifications_active, size: 18),
              label: const Text('Allow access'),
            )
          else
            FilledButton.tonalIcon(
              onPressed: () async {
                final uri = Uri.parse(
                  'https://www.google.com/maps/dir/?api=1&travelmode=driving',
                );
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.map, size: 18),
              label: const Text('Open Maps'),
            ),
        ],
      ),
    );
  }
}

class _ClusterPreview extends StatelessWidget {
  const _ClusterPreview({required this.nav});
  final NavPreview nav;

  @override
  Widget build(BuildContext context) {
    final ink = context.semantic.panelInk;
    final glass = context.semantic.panel;
    final active = nav.active;
    final road = shortRoadName(nav.road, maxChars: 14);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass,
        borderRadius: BorderRadius.circular(AppShapes.card),
        border: Border.all(color: ink.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: context.surfaces.glow.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: active
                      ? context.surfaces.accent
                      : ink.withValues(alpha: 0.3),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                active ? 'ON THE SCOOTER DISPLAY' : 'SCOOTER DISPLAY IDLE',
                style: context.text.labelSmall!.copyWith(
                  color: ink.withValues(alpha: 0.5),
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.two_wheeler,
                size: 15,
                color: ink.withValues(alpha: 0.4),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                active ? maneuverIcon(nav.maneuver) : Icons.navigation,
                size: 46,
                color: active
                    ? context.surfaces.accent
                    : ink.withValues(alpha: 0.3),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueUnit(
                      value: active && nav.distanceM != null
                          ? Fmt.distanceValue(nav.distanceM!)
                          : '—',
                      unit: active && nav.distanceM != null
                          ? Fmt.distanceUnit(nav.distanceM!)
                          : null,
                      valueStyle: context.text.headlineLarge!.copyWith(
                        fontSize: 38,
                        color: ink,
                      ),
                      unitStyle: context.text.titleSmall!.copyWith(
                        color: ink.withValues(alpha: 0.55),
                      ),
                    ),
                    Text(
                      active && road.isNotEmpty
                          ? road
                          : 'Waiting for directions',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium!.copyWith(
                        color: ink.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
              if (active && nav.remainingMin != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${nav.remainingMin}',
                      style: emphasized(
                        context.text.headlineMedium!.copyWith(
                          color: ink,
                          fontSize: 30,
                        ),
                      ),
                    ),
                    Text(
                      'min left',
                      style: context.text.labelSmall!.copyWith(
                        color: ink.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteListEmpty extends StatelessWidget {
  const _RouteListEmpty({required this.nav});
  final NavPreview nav;

  @override
  Widget build(BuildContext context) {
    final access = AppScope.of(context).notificationAccess;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Column(
        children: [
          ListRow(
            title: 'Turn-by-turn is read from Maps',
            supporting: access
                ? 'Notification access is allowed, so each turn is mirrored.'
                : 'Tap Allow access above so MyScooty can mirror each turn.',
            icon: access ? Icons.check_circle_outline : Icons.alt_route,
            iconBackground: access
                ? context.colors.primaryContainer
                : context.colors.surfaceContainerHigh,
            iconColor: access
                ? context.colors.onPrimaryContainer
                : context.colors.onSurfaceVariant,
          ),
          ListRow(
            title: 'Nothing is recorded',
            supporting: 'Navigation history stays on your phone.',
            icon: Icons.lock_outline,
            iconBackground: context.colors.surfaceContainerHigh,
          ),
        ],
      ),
    );
  }
}
