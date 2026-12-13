import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import 'ride_detail_screen.dart';

class RidesScreen extends StatefulWidget {
  const RidesScreen({super.key});

  @override
  State<RidesScreen> createState() => _RidesScreenState();
}

class _RidesScreenState extends State<RidesScreen> {
  int _period = 0;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = state.now;
    final all = state.rides;
    final cutoff = switch (_period) {
      0 => now.subtract(const Duration(days: 7)),
      1 => now.subtract(const Duration(days: 30)),
      _ => DateTime.fromMillisecondsSinceEpoch(0),
    };
    final rides = all.where((ride) => ride.start.isAfter(cutoff)).toList();
    final totals = totalsOf(rides);

    return AppScreen(
      title: 'Rides',
      subtitle: 'Recorded automatically while you ride',
      children: [
        _SummaryCard(totals: totals, rides: rides, now: now),
        const Gap(AppSpacing.section),
        Segmented(
          labels: const ['This week', '30 days', 'All time'],
          selected: _period,
          onChanged: (index) => setState(() => _period = index),
        ),
        const Gap(AppSpacing.gap),
        if (rides.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.route,
              title: 'No rides yet',
              message:
                  'Connect your scooter and ride. Trips of 250 m or more '
                  'are saved automatically.',
            ),
          )
        else
          ..._grouped(context, state, rides),
      ],
    );
  }

  List<Widget> _grouped(
    BuildContext context,
    AppState state,
    List<Ride> rides,
  ) {
    final widgets = <Widget>[];
    DateTime? lastDay;
    for (final ride in rides) {
      final day = DateTime(ride.start.year, ride.start.month, ride.start.day);
      if (lastDay == null || day != lastDay) {
        if (widgets.isNotEmpty) widgets.add(const Gap(AppSpacing.gap));
        widgets.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text(
              _dayLabel(day, state.now),
              style: context.text.labelMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
                letterSpacing: 0.4,
              ),
            ),
          ),
        );
        lastDay = day;
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _RideCard(
            ride: ride,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => RideDetailScreen(ride: ride)),
            ),
            onDelete: () => _confirmDelete(state, ride),
          ),
        ),
      );
    }
    return widgets;
  }

  Future<void> _confirmDelete(AppState state, Ride ride) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this ride?'),
        content: Text(
          '${ride.title} on ${Fmt.dateLong(ride.start)} will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await state.deleteRide(ride.id);
  }

  String _dayLabel(DateTime day, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return Fmt.dateLong(day);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.totals,
    required this.rides,
    required this.now,
  });

  final RideTotals totals;
  final List<Ride> rides;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Distance',
                      style: context.text.labelMedium!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    ValueUnit(
                      value: Fmt.decimal(totals.distanceM / 1000, 1),
                      unit: 'km',
                      valueStyle: context.text.displaySmall,
                      unitStyle: context.text.titleMedium,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Rides',
                    style: context.text.labelMedium!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  Text('${totals.rides}', style: context.text.headlineMedium),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 72,
            child: WeekBars(rides: rides, now: now),
          ),
          const SizedBox(height: 12),
          Divider(color: context.colors.outlineVariant.withValues(alpha: 0.4)),
          const SizedBox(height: 12),
          Row(
            children: [
              _MiniStat(
                icon: Icons.speed,
                label: 'Top speed',
                value: '${totals.topKmh.round()} km/h',
              ),
              _MiniStat(
                icon: Icons.timer_outlined,
                label: 'Time',
                value: Fmt.duration(totals.seconds),
              ),
              _MiniStat(
                icon: Icons.eco,
                label: 'Efficiency',
                value: _efficiency(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _efficiency() {
    final used = rides
        .where((r) => r.batteryUsed != null && r.batteryUsed! > 0)
        .fold<double>(0, (sum, r) => sum + r.batteryUsed!);
    if (used <= 0) return Fmt.none;
    return '${(totals.distanceM / 1000 / math.max(1.0, used)).toStringAsFixed(2)} km/%';
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: context.colors.onSurfaceVariant),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: context.text.titleSmall!.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RideCard extends StatelessWidget {
  const _RideCard({required this.ride, required this.onTap, this.onDelete});

  final Ride ride;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          RouteThumbnail(track: ride.track, size: 62),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ride.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '${Fmt.clock(ride.start)} · ${Fmt.duration(ride.durationS)}'
                  '${ride.batteryUsed == null ? '' : ' · ${ride.batteryUsed!.toStringAsFixed(1)}% battery'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.speed,
                      size: 12,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${ride.avgKmh.round()} avg · ${ride.peakKmh.round()} top',
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ValueUnit(
                value: Fmt.distanceValue(ride.distanceM),
                unit: Fmt.distanceUnit(ride.distanceM),
                valueStyle: context.text.titleMedium,
                unitStyle: context.text.labelSmall,
              ),
              const SizedBox(height: 6),
              if (onDelete != null)
                InkWell(
                  onTap: onDelete,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.delete_outline,
                      size: 17,
                      color: context.colors.onSurfaceVariant.withValues(
                        alpha: 0.65,
                      ),
                    ),
                  ),
                )
              else
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: context.colors.onSurfaceVariant.withValues(
                    alpha: 0.65,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
