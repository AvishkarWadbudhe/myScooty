import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  int _period = 1;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = state.now;
    final cutoff = switch (_period) {
      0 => now.subtract(const Duration(days: 7)),
      1 => now.subtract(const Duration(days: 30)),
      _ => DateTime.fromMillisecondsSinceEpoch(0),
    };
    final rides = state.rides.where((r) => r.start.isAfter(cutoff)).toList();
    final sessions = state.chargingSessions
        .where((s) => s.start.isAfter(cutoff))
        .toList();
    final telemetry = state.telemetryPoints
        .where((t) => t.time.isAfter(cutoff))
        .toList();
    final totals = totalsOf(rides);

    final healthValues = bucketAverages(telemetry, (t) => t.health, 28);
    final tempValues = bucketAverages(telemetry, (t) => t.temperatureC, 28);
    final socValues = bucketAverages(telemetry, (t) => t.soc, 28);
    final dailyKm = _dailyDistances(rides, now, days: _period == 0 ? 7 : 14);

    final efficiencySamples = rides
        .where((r) => r.batteryUsed != null && r.batteryUsed! >= 1)
        .map((r) => r.distanceM / 1000 / r.batteryUsed!)
        .toList()
        .reversed
        .toList();

    final healthNow = state.battery.health;
    double? healthFirst;
    for (final point in telemetry) {
      if (point.health != null) {
        healthFirst = point.health;
        break;
      }
    }
    final healthDrift = healthNow != null && healthFirst != null
        ? healthNow - healthFirst
        : null;

    final averageRate = sessions.isEmpty
        ? null
        : sessions.fold<double>(0, (sum, s) => sum + s.percentPerHour) /
              sessions.length;

    return AppScreen(
      title: 'Insights',
      subtitle: 'Battery, charging and riding trends',
      children: [
        Segmented(
          labels: const ['7 days', '30 days', 'All time'],
          selected: _period,
          onChanged: (index) => setState(() => _period = index),
        ),
        const Gap(AppSpacing.gap),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  StatChip(
                    icon: Icons.eco,
                    value: Fmt.decimal(
                      math.max(0, totals.distanceM / 1000 * 0.048),
                      1,
                    ),
                    unit: 'kg CO₂',
                    note: 'saved',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TrendChart(values: dailyKm, height: 110, minY: 0, unit: 'km'),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Fact(
                    icon: Icons.route,
                    value: '${totals.rides}',
                    label: 'rides',
                  ),
                  _Fact(
                    icon: Icons.timer_outlined,
                    value: Fmt.duration(totals.seconds),
                    label: 'moving',
                  ),
                  _Fact(
                    icon: Icons.speed,
                    value: '${totals.topKmh.round()}',
                    label: 'km/h top',
                  ),
                ],
              ),
            ],
          ),
        ),
        const Gap(AppSpacing.section),
        SectionHeader('Battery'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconCircle(
                    icon: Icons.favorite,
                    background: context.colors.primaryContainer,
                    color: context.colors.onPrimaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'State of health',
                          style: context.text.titleMedium,
                        ),
                        Text(
                          healthDrift == null
                              ? 'Reported by both packs'
                              : '${healthDrift >= 0 ? '+' : ''}${healthDrift.toStringAsFixed(2)} points over this period',
                          style: context.text.bodySmall!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ValueUnit(
                    value: healthNow == null
                        ? Fmt.none
                        : healthNow.toStringAsFixed(1),
                    unit: '%',
                    valueStyle: context.text.headlineSmall,
                    unitStyle: context.text.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TrendChart(
                values: healthValues,
                height: 120,
                color: context.colors.primary,
                yStep: 0.2,
                unit: '%',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _BatteryPill(
                      label: 'Front',
                      value: state.battery.front.soc,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _BatteryPill(
                      label: 'Rear',
                      value: state.battery.rear.soc,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _BatteryPill(
                      label: 'Temp',
                      value: state.battery.temperatureC,
                      suffix: ' °C',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Charge trace · ${socValues.isEmpty ? 'no data' : '${socValues.length} samples'}',
                style: context.text.labelSmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Sparkline(values: socValues, height: 40),
            ],
          ),
        ),
        const Gap(AppSpacing.section),
        SectionHeader('Charging'),
        AppCard(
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
                          'Average rate',
                          style: context.text.labelMedium!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                        ValueUnit(
                          value: averageRate == null
                              ? Fmt.none
                              : averageRate.toStringAsFixed(1),
                          unit: '%/h',
                          valueStyle: context.text.headlineMedium,
                          unitStyle: context.text.titleSmall,
                        ),
                      ],
                    ),
                  ),
                  StatChip(
                    icon: Icons.bolt,
                    value: '${sessions.length}',
                    unit: sessions.length == 1 ? 'session' : 'sessions',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (sessions.isEmpty)
                Text(
                  'Charging sessions appear here once the scooter reports a '
                  'charge.',
                  style: context.text.bodySmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                )
              else ...[
                TrendChart(
                  values: sessions
                      .map((s) => s.percentPerHour)
                      .toList()
                      .reversed
                      .toList(),
                  height: 100,
                  minY: 0,
                  unit: '%/h',
                ),
                const SizedBox(height: 10),
                for (final session in sessions.take(3))
                  _SessionRow(session: session, now: now),
              ],
            ],
          ),
        ),
        const Gap(AppSpacing.section),
        SectionHeader('Efficiency'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Kilometres per percent of charge, ride by ride.',
                      style: context.text.bodyMedium!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  StatChip(
                    icon: Icons.eco,
                    value: state.efficiency.kmPerPercent.toStringAsFixed(2),
                    unit: 'km/%',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TrendChart(values: efficiencySamples, height: 110, unit: 'km/%'),
            ],
          ),
        ),
        const Gap(AppSpacing.section),
        SectionHeader('Highlights'),
        ListGroup(
          children: [
            ListRow(
              title: 'Longest ride',
              supporting: _longestRide(rides)?.title ?? 'No rides yet',
              icon: Icons.route,
              trailingText: _longestRide(rides) == null
                  ? null
                  : Fmt.distance(_longestRide(rides)!.distanceM),
            ),
            ListRow(
              title: 'Most ridden',
              supporting: _mostVisited(rides) ?? 'No places yet',
              icon: Icons.place,
            ),
            ListRow(
              title: 'Odometer',
              supporting: state.odometerIsRecorded
                  ? 'MyScooty total, from your recorded rides'
                  : 'Reported by the scooter',
              icon: Icons.speed,
              trailingText: '${state.odometerKm.toStringAsFixed(0)} km',
            ),
            ListRow(
              title: 'Battery temperatures',
              supporting: tempValues.isEmpty
                  ? 'No data'
                  : '${tempValues.reduce(math.min).toStringAsFixed(0)}–${tempValues.reduce(math.max).toStringAsFixed(0)} °C this period',
              icon: Icons.thermostat,
              trailingText: state.battery.temperatureC == null
                  ? Fmt.none
                  : '${state.battery.temperatureC!.toStringAsFixed(0)} °C',
            ),
          ],
        ),
        const Gap(AppSpacing.gap),
        Text(
          'Trends use only what the scooter reports. Nothing leaves this phone.',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }

  List<double> _dailyDistances(
    List<Ride> rides,
    DateTime now, {
    required int days,
  }) {
    final out = <double>[];
    for (var i = days - 1; i >= 0; i--) {
      final day = DateTime(now.year, now.month, now.day - i);
      var meters = 0.0;
      for (final ride in rides) {
        if (ride.start.year == day.year &&
            ride.start.month == day.month &&
            ride.start.day == day.day) {
          meters += ride.distanceM;
        }
      }
      out.add(meters / 1000);
    }
    return out;
  }

  Ride? _longestRide(List<Ride> rides) {
    if (rides.isEmpty) return null;
    return rides.reduce((a, b) => a.distanceM >= b.distanceM ? a : b);
  }

  String? _mostVisited(List<Ride> rides) {
    if (rides.isEmpty) return null;
    final counts = <String, int>{};
    for (final ride in rides) {
      counts[ride.endPlace] = (counts[ride.endPlace] ?? 0) + 1;
    }
    final top = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return '${top.key} · ${top.value} ${top.value == 1 ? 'stop' : 'stops'}';
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, size: 15, color: context.colors.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall!.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  label,
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BatteryPill extends StatelessWidget {
  const _BatteryPill({
    required this.label,
    required this.value,
    this.suffix = '%',
  });

  final String label;
  final double? value;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.text.labelSmall!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value == null ? Fmt.none : '${value!.toStringAsFixed(1)}$suffix',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.titleSmall!.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session, required this.now});

  final ChargingSession session;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(Icons.bolt, size: 16, color: context.colors.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${Fmt.date(session.start)} · ${Fmt.clock(session.start)}',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            '+${(session.socEnd - session.socStart).toStringAsFixed(0)}% · '
            '${Fmt.duration(session.durationS)}',
            style: context.text.bodySmall!.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
