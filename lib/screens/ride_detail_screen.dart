import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

/// Full-screen ride detail: route, key numbers, speed trace and battery use.
class RideDetailScreen extends StatelessWidget {
  const RideDetailScreen({super.key, required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final batteryUsed = ride.batteryUsed;
    final efficiency = ride.batteryUsed != null && ride.batteryUsed! > 0
        ? ride.distanceM / 1000 / ride.batteryUsed!
        : null;
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(Fmt.dateLong(ride.start)),
        actions: const [SizedBox(width: 8)],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.margin,
            4,
            AppSpacing.margin,
            40,
          ),
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSpacing.maxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RouteHero(ride: ride),
                    const SizedBox(height: AppSpacing.gap),
                    AppCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(ride.title, style: context.text.titleLarge),
                          const SizedBox(height: 4),
                          Text(
                            '${Fmt.clock(ride.start)} – ${Fmt.clock(ride.end)} · ${Fmt.duration(ride.durationS)}',
                            style: context.text.bodyMedium!.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: ValueUnit(
                                  value: Fmt.distanceValue(ride.distanceM),
                                  unit: Fmt.distanceUnit(ride.distanceM),
                                  valueStyle: context.text.headlineLarge,
                                  unitStyle: context.text.titleSmall,
                                ),
                              ),
                              Expanded(
                                child: ValueUnit(
                                  value: ride.peakKmh.round().toString(),
                                  unit: 'km/h peak',
                                  valueStyle: context.text.headlineLarge,
                                  unitStyle: context.text.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Divider(
                            color: context.colors.outlineVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _DetailRow(
                            icon: Icons.av_timer,
                            label: 'Moving time',
                            value: Fmt.duration(ride.durationS),
                          ),
                          _DetailRow(
                            icon: Icons.speed,
                            label: 'Average speed',
                            value: '${ride.avgKmh.toStringAsFixed(0)} km/h',
                          ),
                          _DetailRow(
                            icon: Icons.battery_4_bar,
                            label: 'Battery used',
                            value: batteryUsed == null
                                ? Fmt.none
                                : '${batteryUsed.toStringAsFixed(1)}%',
                          ),
                          _DetailRow(
                            icon: Icons.eco,
                            label: 'Efficiency',
                            value: efficiency == null
                                ? Fmt.none
                                : '${efficiency.toStringAsFixed(2)} km/%',
                          ),
                          _DetailRow(
                            icon: Icons.bolt,
                            label: 'Energy',
                            value: batteryUsed == null || ride.socStart == null
                                ? Fmt.none
                                : '${(ride.socStart! - ride.socEnd!).toStringAsFixed(1)}% of pack',
                            last: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.gap),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SectionHeader('Speed over time'),
                          const SizedBox(height: 4),
                          SpeedChart(speeds: ride.speeds),
                        ],
                      ),
                    ),
                    if (batteryUsed != null && batteryUsed > 0) ...[
                      const SizedBox(height: AppSpacing.gap),
                      AppCard(
                        child: Row(
                          children: [
                            IconCircle(
                              icon: Icons.trending_down,
                              background: context.colors.primaryContainer,
                              color: context.colors.onPrimaryContainer,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Used ${batteryUsed.toStringAsFixed(1)}% of the pack',
                                    style: context.text.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    efficiency == null
                                        ? ''
                                        : 'That is ${efficiency.toStringAsFixed(2)} km per percent, '
                                              'against a 1.12 km standard.',
                                    style: context.text.bodySmall!.copyWith(
                                      color: context.colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteHero extends StatelessWidget {
  const _RouteHero({required this.ride});
  final Ride ride;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppShapes.card),
      child: Container(
        height: 250,
        color: context.colors.surfaceContainer,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: RoutePainter(
                track: ride.track,
                color: context.colors.primary,
                startColor: context.colors.onSurface,
                strokeWidth: 3.2,
                gridColor: context.colors.outlineVariant.withValues(
                  alpha: 0.22,
                ),
              ),
            ),
            Positioned(
              left: 16,
              bottom: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerHighest.withValues(
                    alpha: 0.86,
                  ),
                  borderRadius: BorderRadius.circular(AppShapes.chip),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.trip_origin,
                      size: 13,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(ride.startPlace, style: context.text.labelMedium),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward,
                      size: 13,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.place, size: 13, color: context.colors.primary),
                    const SizedBox(width: 4),
                    Text(ride.endPlace, style: context.text.labelMedium),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: context.colors.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: context.text.bodyLarge!.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Seven-day distance histogram used on the Rides tab header.
class WeekBars extends StatelessWidget {
  const WeekBars({super.key, required this.rides, required this.now});

  final List<Ride> rides;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final days = <DateTime>[];
    for (var i = 6; i >= 0; i--) {
      days.add(DateTime(now.year, now.month, now.day - i));
    }
    final totals = <double>[];
    for (final day in days) {
      var meters = 0.0;
      for (final ride in rides) {
        if (ride.start.year == day.year &&
            ride.start.month == day.month &&
            ride.start.day == day.day) {
          meters += ride.distanceM;
        }
      }
      totals.add(meters);
    }
    final maxMeters = math.max(1.0, totals.reduce(math.max));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(days.length, (i) {
        final selected = i == days.length - 1;
        final ratio = totals[i] / maxMeters;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                      height: math.max(4, 52 * ratio),
                      decoration: BoxDecoration(
                        color: totals[i] <= 0
                            ? context.colors.surfaceContainerHighest
                            : selected
                            ? context.colors.primary
                            : context.colors.primary.withValues(alpha: 0.32),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][days[i].weekday -
                      1],
                  style: context.text.labelSmall!.copyWith(
                    color: selected
                        ? context.colors.onSurface
                        : context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}
