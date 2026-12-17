import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/banners.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/instrument_cluster.dart';
import 'ride_detail_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onOpenNavigate,
    required this.onOpenRides,
    required this.onOpenScooter,
  });

  final VoidCallback onOpenNavigate;
  final VoidCallback onOpenRides;
  final VoidCallback onOpenScooter;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final range = state.range;
    final battery = state.battery;
    final efficiency = state.efficiency;
    final week = state.weekTotals;
    final today = state.todayTotals;
    final health = battery.health;
    final lastRide = state.lastRide;

    return AppScreen(
      title: state.scooterName,
      subtitle: '${Fmt.dateLong(state.now)} · ${state.driveState.label}',
      trailing: [ConnectionChip(onTap: () => _showLinkSheet(context, state))],
      children: [
        SizedBox(
          height: 360,
          child: InstrumentCluster(
            onRangeTap: () => _explainRange(context, state),
            onBatteryTap: () => _explainBattery(context, state),
            onOdometerTap: () => _explainOdometer(context, state),
          ),
        ),
        if (state.nav.active) ...[
          const Gap(AppSpacing.gap),
          NavBanner(onTap: onOpenNavigate),
        ],
        if (state.call.inCall) ...[
          const Gap(AppSpacing.gap),
          const CallBanner(),
        ],
        if (state.media != null) ...[
          const Gap(AppSpacing.gap),
          const MediaBanner(),
        ],
        const Gap(AppSpacing.section),
        _todaySection(
          context,
          state: state,
          today: today,
          week: week,
          efficiency: efficiency,
          health: health,
          range: range,
        ),
        const Gap(AppSpacing.section),
        _batterySection(context, state, battery),
        if (!state.linked) ...[
          const Gap(AppSpacing.section),
          _ConnectCard(onTap: onOpenScooter),
        ],
        const Gap(AppSpacing.section),
        _parkingSection(context, state),
        if (lastRide != null) ...[
          const Gap(AppSpacing.section),
          _RecentRide(
            ride: lastRide,
            onOpen: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => RideDetailScreen(ride: lastRide),
              ),
            ),
            onAll: onOpenRides,
          ),
        ],
        const Gap(AppSpacing.gap),
        Center(
          child: Text(
            'Not affiliated with Hero MotoCorp or Vida',
            style: context.text.labelSmall!.copyWith(
              color: context.colors.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ),
        ),
      ],
    );
  }

  Widget _todaySection(
    BuildContext context, {
    required AppState state,
    required RideTotals today,
    required RideTotals week,
    required LearnedEfficiency efficiency,
    required double? health,
    required RangeEstimate? range,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Today',
          trailing: Text(
            '${today.rides} ${today.rides == 1 ? 'ride' : 'rides'}',
            style: context.text.labelMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        TileGrid(
          children: [
            MetricTile(
              icon: Icons.route,
              label: 'Range',
              value: range == null ? Fmt.none : Fmt.decimal(range.km, 0),
              unit: 'km',
              note: range == null
                  ? null
                  : range.estimated
                  ? 'est.'
                  : 'learned',
              tone: MetricTone.primary,
              stale: range == null,
              onTap: () => _explainRange(context, state),
            ),
            MetricTile(
              icon: Icons.today,
              label: 'Ridden today',
              value: Fmt.decimal(
                (today.distanceM +
                        (state.ride.riding ? state.ride.distanceM : 0)) /
                    1000,
                1,
              ),
              unit: 'km',
              tone: MetricTone.neutral,
            ),
            MetricTile(
              icon: Icons.insights,
              label: 'This week',
              value: Fmt.decimal(week.distanceM / 1000, 1),
              unit: 'km',
              note: '${week.rides}',
              tone: MetricTone.neutral,
            ),
            MetricTile(
              icon: Icons.eco,
              label: 'Efficiency',
              value: efficiency.kmPerPercent.toStringAsFixed(2),
              unit: 'km/%',
              note: efficiency.learned ? null : 'est.',
              tone: MetricTone.tertiary,
              onTap: () => _explainEfficiency(context, state),
            ),
            MetricTile(
              icon: Icons.favorite,
              label: 'Battery health',
              value: health == null ? Fmt.none : health.toStringAsFixed(1),
              unit: '%',
              stale: health == null,
              tone: MetricTone.primary,
              onTap: () => _explainBattery(context, state),
            ),
            MetricTile(
              icon: Icons.balance,
              label: 'Pack balance',
              value: state.battery.imbalance == null
                  ? Fmt.none
                  : state.battery.imbalance!.toStringAsFixed(1),
              unit: '%',
              note: 'front vs rear',
              stale: state.battery.imbalance == null,
              onTap: () => _explainBattery(context, state),
            ),
          ],
        ),
      ],
    );
  }

  Widget _batterySection(
    BuildContext context,
    AppState state,
    BatterySnapshot battery,
  ) {
    final soc = battery.socOrPackAverage;
    final health = battery.health;
    final temperature = battery.temperatureC;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Battery',
          trailing: Text(
            battery.imbalance == null
                ? 'Packs report separately'
                : '${battery.imbalance!.toStringAsFixed(1)}% apart',
            style: context.text.labelMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        AppCard(
          onTap: () => _explainBattery(context, state),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          soc == null ? Fmt.none : soc.toStringAsFixed(0),
                          style: emphasized(
                            context.text.displaySmall!.copyWith(
                              fontSize: 48,
                              height: 1,
                              color: context.semantic.battery(soc),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '%',
                          style: context.text.titleLarge!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatChip(
                    icon: Icons.favorite,
                    value: health == null
                        ? Fmt.none
                        : health.toStringAsFixed(1),
                    unit: '%',
                    note: 'health',
                    tone: context.semantic.success,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _PackGauge(
                      label: 'Front pack',
                      soc: battery.front.soc,
                      color: context.semantic.battery(battery.front.soc),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PackGauge(
                      label: 'Rear pack',
                      soc: battery.rear.soc,
                      color: context.semantic.battery(battery.rear.soc),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PackGauge(
                      label: 'Temperature',
                      soc: temperature,
                      unit: '°C',
                      color: context.semantic.charging,
                      max: 70,
                    ),
                  ),
                ],
              ),
              if (battery.charging) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.bolt,
                      size: 16,
                      color: context.semantic.charging,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Charging now · packs balancing',
                      style: context.text.bodySmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _parkingSection(BuildContext context, AppState state) {
    final spot = state.parkedSpot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Where it is parked',
          trailing: spot == null
              ? null
              : Text(
                  Fmt.parkedAgo(spot.time, state.now),
                  style: context.text.labelMedium!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
        ),
        AppCard(
          padding: const EdgeInsets.all(12),
          onTap: spot == null ? null : () => _openMaps(spot.lat, spot.lng),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ParkedMap(spot: spot),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Icon(Icons.place, size: 18, color: context.colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spot?.place ?? 'Parking spot not recorded',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall,
                          ),
                          Text(
                            spot == null
                                ? 'Recorded when you park'
                                : '±${spot.accuracyM.round()} m accuracy',
                            style: context.text.bodySmall!.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (spot != null)
                      TonalButton(
                        label: 'Walk back',
                        icon: Icons.directions_walk,
                        dense: true,
                        onPressed: () => _openMaps(spot.lat, spot.lng),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openMaps(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=walking',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      // No handler installed; the sheet is still useful as a record.
    }
  }

  void _explainRange(BuildContext context, AppState state) {
    final range = state.range;
    final efficiency = state.efficiency;
    final soc = state.battery.socOrPackAverage;
    final mode = range?.mode ?? state.rideMode;
    final spark = bucketAverages(state.telemetryPoints, (point) => point.rangeKm, 24);
    showExplain(
      context,
      ExplainData(
        icon: Icons.route,
        title: 'Range',
        value: range == null ? Fmt.none : Fmt.decimal(range.km, 0),
        unit: range == null ? null : 'km',
        note: range?.estimated == true ? 'est.' : null,
        meaning: range == null
            ? 'Range appears once the scooter reports a state of charge.'
            : 'Top speed sets the estimate: Eco allows 45 km/h, Ride 70 km/h '
                  'and Sport 80 km/h. Faster modes use more energy per '
                  'kilometre. The base figure is '
                  '${efficiency.kmPerPercent.toStringAsFixed(2)} km per percent, '
                  '${range.learned ? 'learned from your rides' : 'a standard starting point'}.',
        rows: [
          ExplainRow(
            'Riding mode',
            mode.label,
            note: '${mode.topSpeedKmh} km/h top speed',
          ),
          if (soc != null && range != null)
            for (final option in RideMode.values)
              ExplainRow(
                '${option.label} range',
                '${range.kmFor(option, soc).toStringAsFixed(0)} km',
                note: 'at ${option.topSpeedKmh} km/h',
              ),
          ExplainRow(
            'State of charge',
            soc == null ? Fmt.none : '${soc.toStringAsFixed(1)}%',
          ),
          ExplainRow(
            'Range per percent',
            '${range?.kmPerPercent.toStringAsFixed(2) ?? efficiency.kmPerPercent.toStringAsFixed(2)} km',
            note: range?.learned == true
                ? 'Adjusted for ${mode.label}'
                : 'Standard, until enough rides',
          ),
          ExplainRow(
            'Usable energy',
            state.battery.total.energy == null
                ? Fmt.none
                : '${state.battery.total.energy!.toStringAsFixed(0)}%',
          ),
        ],
        spark: spark,
      ),
    );
  }

  void _explainBattery(BuildContext context, AppState state) {
    final battery = state.battery;
    final health = battery.health;
    final soc = battery.socOrPackAverage;
    final spark = bucketAverages(state.telemetryPoints, (point) => point.soc, 24);
    showExplain(
      context,
      ExplainData(
        icon: battery.charging
            ? Icons.battery_charging_full
            : Icons.battery_5_bar,
        title: 'Battery',
        value: soc == null ? Fmt.none : soc.toStringAsFixed(0),
        unit: '%',
        meaning: battery.charging
            ? 'Charging now. Both packs are balanced while the charger is '
                  'connected; the rate slows as the pack approaches full.'
            : 'State of charge and health come from the BMS. The scooter has '
                  'two traction packs, shown here front and rear; the plaintext '
                  'Vida protocol does not expose a separate 12 V auxiliary '
                  'battery, so neither is invented.',
        rows: [
          ExplainRow(
            'State of charge',
            soc == null ? Fmt.none : '${soc.toStringAsFixed(1)}%',
            note: battery.soc == null && soc != null ? 'Pack average' : null,
          ),
          ExplainRow(
            'Pack health',
            health == null ? Fmt.none : '${health.toStringAsFixed(1)}%',
            note: 'Average of both packs',
          ),
          ExplainRow(
            'Front pack',
            battery.front.soc == null
                ? Fmt.none
                : '${battery.front.soc!.toStringAsFixed(1)}%',
            note: battery.front.health == null
                ? null
                : '${battery.front.health!.toStringAsFixed(1)}% health',
          ),
          ExplainRow(
            'Rear pack',
            battery.rear.soc == null
                ? Fmt.none
                : '${battery.rear.soc!.toStringAsFixed(1)}%',
            note: battery.rear.health == null
                ? null
                : '${battery.rear.health!.toStringAsFixed(1)}% health',
          ),
          ExplainRow(
            'Balance',
            battery.imbalance == null
                ? Fmt.none
                : '${battery.imbalance!.toStringAsFixed(1)} points',
            note: battery.imbalance != null && battery.imbalance! > 3
                ? 'Higher than usual'
                : 'Normal',
          ),
          ExplainRow(
            'Temperature',
            battery.temperatureC == null
                ? Fmt.none
                : '${battery.temperatureC!.toStringAsFixed(0)} °C',
          ),
          ExplainRow(
            'Battery voltage',
            state.telemetry.batteryVoltageV == null
                ? Fmt.none
                : '${state.telemetry.batteryVoltageV!.toStringAsFixed(1)} V',
            note: state.telemetry.batteryVoltageV == null
                ? 'Not reported by this protocol yet'
                : null,
          ),
          ExplainRow(
            'Battery current',
            state.telemetry.batteryCurrentA == null
                ? Fmt.none
                : '${state.telemetry.batteryCurrentA!.toStringAsFixed(1)} A',
            note: state.telemetry.batteryCurrentA == null
                ? 'Not reported by this protocol yet'
                : null,
          ),
          ExplainRow(
            'BMS decode',
            state.telemetry.confidence.label,
            note: 'VIDA VX2 reference mapping',
          ),
        ],
        spark: spark,
      ),
    );
  }

  void _explainOdometer(BuildContext context, AppState state) {
    final odo = state.odometerKm;
    showExplain(
      context,
      ExplainData(
        icon: Icons.speed,
        title: 'Odometer',
        value: Fmt.decimal(odo, 1),
        unit: 'km',
        note: state.odometerIsRecorded ? 'recorded here' : null,
        meaning:
            'The Vida TCU does not broadcast a total distance over the '
            'plaintext services. MyScooty keeps a running total from the rides '
            'it records, so the number finally appears. Set the scooter\'s '
            'current reading once to line it up with the cluster.',
        rows: [
          ExplainRow(
            'Rides recorded here',
            '${state.rides.length}',
            note: state.rides.isEmpty
                ? 'Distance starts from the calibrated base'
                : Fmt.distance(
                    state.rides.fold<double>(
                      0,
                      (sum, ride) => sum + ride.distanceM,
                    ),
                  ),
          ),
          if (state.rides.isNotEmpty)
            ExplainRow(
              'Latest ride',
              Fmt.decimal(state.rides.first.distanceM / 1000, 1),
              note: Fmt.date(state.rides.first.start),
            ),
        ],
        detail: SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            onPressed: () => _calibrateOdometer(context, state),
            icon: const Icon(Icons.edit_road, size: 18),
            label: const Text('Set actual reading'),
          ),
        ),
      ),
    );
  }

  Future<void> _calibrateOdometer(BuildContext context, AppState state) async {
    final controller = TextEditingController(
      text: state.odometerKm.toStringAsFixed(0),
    );
    final km = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Odometer reading'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Kilometres shown on the scooter',
            suffixText: 'km',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              Navigator.of(context).pop(value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (km != null && km >= 0) {
      await state.calibrateOdometer(km);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Odometer aligned to ${km.toStringAsFixed(0)} km'),
          ),
        );
      }
    }
  }

  void _explainEfficiency(BuildContext context, AppState state) {
    final efficiency = state.efficiency;
    final rides = state.rides
        .where(
          (ride) =>
              ride.distanceM >= 3000 &&
              ride.batteryUsed != null &&
              ride.batteryUsed! >= 2,
        )
        .take(5)
        .toList();
    showExplain(
      context,
      ExplainData(
        icon: Icons.eco,
        title: 'Efficiency',
        value: efficiency.kmPerPercent.toStringAsFixed(2),
        unit: 'km/%',
        note: efficiency.learned ? 'learned' : 'standard',
        meaning:
            'How far the scooter actually travels on one percent of '
            'charge. MyScooty starts at 1.12 km per percent and blends learning '
            'from rides of 3 km or more that use at least 2%.',
        rows: [
          for (final ride in rides)
            ExplainRow(
              '${Fmt.date(ride.start)} · ${ride.startPlace}',
              '${(ride.distanceM / 1000 / ride.batteryUsed!).toStringAsFixed(2)} km/%',
              note: Fmt.distance(ride.distanceM),
            ),
        ],
      ),
    );
  }

  void _showLinkSheet(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) => AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final (label, icon, tone) = switch (state.linkPhase) {
            LinkPhase.connecting => (
              state.reconnecting ? 'Reconnecting' : 'Connecting',
              Icons.bluetooth_searching,
              context.semantic.warning,
            ),
            LinkPhase.ready =>
              state.linkLive
                  ? ('Live', Icons.bluetooth_connected, context.colors.primary)
                  : (
                      'Connected, no data',
                      Icons.bluetooth_connected,
                      context.semantic.warning,
                    ),
            LinkPhase.idle => (
              'Offline',
              Icons.bluetooth_disabled,
              context.colors.onSurfaceVariant,
            ),
          };
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              20 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconCircle(
                      icon: icon,
                      background: context.colors.secondaryContainer,
                      color: tone,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Scooter link', style: context.text.titleLarge),
                          Text(
                            state.scooterBleName ?? 'No scooter connected',
                            style: context.text.bodySmall!.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ListGroup(
                  children: [
                    ListRow(
                      title: state.scooterName,
                      supporting: state.scooterBleName ?? 'Not connected',
                      icon: Icons.electric_scooter,
                      trailingText: label,
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpenScooter();
                      },
                    ),
                    ListRow(
                      title: 'Manage scooters',
                      supporting: 'Pair, rename or forget a Vida TCU',
                      icon: Icons.settings_bluetooth,
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpenScooter();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (state.linkPhase == LinkPhase.idle)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => state.connectActive(),
                      icon: const Icon(Icons.bluetooth),
                      label: const Text('Reconnect'),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => state.disconnect(),
                      icon: const Icon(Icons.link_off),
                      label: const Text('Disconnect'),
                    ),
                  ),
                if (state.linkError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    state.linkError!,
                    style: context.text.bodySmall!.copyWith(
                      color: context.semantic.warning,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Read-only telemetry over the plaintext Vida services. '
                  'Commands are never sent.',
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ConnectCard extends StatelessWidget {
  const _ConnectCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      color: context.colors.primaryContainer,
      child: Row(
        children: [
          Icon(
            Icons.bluetooth_searching,
            size: 30,
            color: context.colors.onPrimaryContainer,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Connect your Vida',
                  style: context.text.titleMedium!.copyWith(
                    color: context.colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Pair the scooter to see live data',
                  style: context.text.bodySmall!.copyWith(
                    color: context.colors.onPrimaryContainer.withValues(
                      alpha: 0.75,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.colors.onPrimaryContainer),
        ],
      ),
    );
  }
}

class _PackGauge extends StatelessWidget {
  const _PackGauge({
    required this.label,
    required this.soc,
    required this.color,
    this.unit = '%',
    this.max = 100,
  });

  final String label;
  final double? soc;
  final String unit;
  final double max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final value = soc;
    final fraction = value == null ? 0.0 : (value / max).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        ValueUnit(
          value: value == null ? Fmt.none : value.toStringAsFixed(0),
          unit: unit,
          valueStyle: context.text.titleLarge!.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
          unitStyle: context.text.labelSmall,
          unitColor: context.colors.onSurfaceVariant,
          spacing: 2,
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(100),
          child: SizedBox(
            height: 6,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: color.withValues(alpha: 0.16)),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: fraction),
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                    builder: (context, t, _) => FractionallySizedBox(
                      widthFactor: t,
                      heightFactor: 1,
                      child: ColoredBox(color: color),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RecentRide extends StatelessWidget {
  const _RecentRide({
    required this.ride,
    required this.onOpen,
    required this.onAll,
  });

  final Ride ride;
  final VoidCallback onOpen;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Last ride',
          trailing: TextButton(
            onPressed: onAll,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('All rides'),
          ),
        ),
        AppCard(
          onTap: onOpen,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              RouteThumbnail(track: ride.track, size: 68),
              const SizedBox(width: 14),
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
                      '${Fmt.ago(ride.start, DateTime.now())} · ${Fmt.duration(ride.durationS)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ValueUnit(
                value: Fmt.distanceValue(ride.distanceM),
                unit: Fmt.distanceUnit(ride.distanceM),
                valueStyle: context.text.titleLarge,
                unitStyle: context.text.labelSmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
