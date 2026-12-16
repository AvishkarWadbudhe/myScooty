import 'package:material_ui/material_ui.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// The Home hero: a warm brand card that puts range first, then the live
/// battery cell and the numbers that matter at a glance.
class InstrumentCluster extends StatelessWidget {
  const InstrumentCluster({
    super.key,
    this.onRangeTap,
    this.onBatteryTap,
    this.onOdometerTap,
  });

  final VoidCallback? onRangeTap;
  final VoidCallback? onBatteryTap;
  final VoidCallback? onOdometerTap;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final battery = state.battery;
    final range = state.range;
    final ride = state.ride;
    final drive = state.driveState;
    final charging = drive == DriveState.charging;
    final ink = context.semantic.brandInk;

    final (label, icon) = switch (drive) {
      DriveState.charging => ('CHARGING', Icons.bolt),
      DriveState.drive => ('ON THE ROAD', Icons.near_me),
      DriveState.standby => ('READY', Icons.power_settings_new),
      _ => ('PARKED', Icons.local_parking),
    };

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: context.semantic.brandGradient,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: context.semantic.brandStart.withValues(alpha: 0.22),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _RoutePainter(color: ink.withValues(alpha: 0.10)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: ink.withValues(alpha: 0.06)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 14, color: ink),
                          const SizedBox(width: 5),
                          Text(
                            label,
                            style: context.text.labelSmall!.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.tune,
                            size: 13,
                            color: ink.withValues(alpha: 0.72),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${state.rideMode.label} ${state.rideMode.topSpeedKmh}',
                            style: context.text.labelSmall!.copyWith(
                              color: ink.withValues(alpha: 0.82),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      state.linked
                          ? Icons.bluetooth_connected
                          : Icons.bluetooth_disabled,
                      size: 16,
                      color: ink.withValues(alpha: 0.45),
                    ),
                  ],
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 360),
                    switchInCurve: Curves.easeOutCubic,
                    child: charging
                        ? _ChargeHero(
                            key: const ValueKey('charge'),
                            battery: battery,
                            target: state.chargeTarget,
                            ride: ride,
                            ink: ink,
                          )
                        : _RangeHero(
                            key: const ValueKey('range'),
                            range: range,
                            battery: battery,
                            target: state.chargeTarget,
                            ink: ink,
                            onRangeTap: onRangeTap,
                            onBatteryTap: onBatteryTap,
                          ),
                  ),
                ),
                _BottomStats(
                  speed: state.speedKmh,
                  battery: battery.socOrPackAverage,
                  health: battery.health,
                  odometer: state.odometerKm,
                  ink: ink,
                  onBatteryTap: onBatteryTap,
                  onOdometerTap: onOdometerTap,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RangeHero extends StatelessWidget {
  const _RangeHero({
    super.key,
    required this.range,
    required this.battery,
    required this.target,
    required this.ink,
    this.onRangeTap,
    this.onBatteryTap,
  });

  final RangeEstimate? range;
  final BatterySnapshot battery;
  final int target;
  final Color ink;
  final VoidCallback? onRangeTap;
  final VoidCallback? onBatteryTap;

  @override
  Widget build(BuildContext context) {
    final soc = battery.socOrPackAverage;
    final mode = range?.mode ?? RideMode.eco;
    final modeLabel = mode.label;
    final topSpeed = mode.topSpeedKmh;
    final note = range == null
        ? 'Waiting for the scooter'
        : '$modeLabel · $topSpeed km/h · '
              '${range!.estimated ? 'estimated' : 'learned'}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Pressable(
            onTap: onRangeTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'RANGE',
                  style: context.text.labelSmall!.copyWith(
                    color: ink.withValues(alpha: 0.55),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 2),
                ValueUnit(
                  value: range == null ? Fmt.none : Fmt.decimal(range!.km, 0),
                  unit: 'km',
                  valueStyle: context.text.displayLarge!.copyWith(
                    color: ink,
                    fontSize: 64,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                  unitStyle: context.text.titleLarge!.copyWith(
                    color: ink.withValues(alpha: 0.65),
                    fontWeight: FontWeight.w600,
                  ),
                  spacing: 6,
                ),
                const SizedBox(height: 4),
                Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall!.copyWith(
                    color: ink.withValues(alpha: 0.62),
                  ),
                ),
                if (soc != null && range != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      for (final candidate in RideMode.values)
                        _ModeRangePill(
                          mode: candidate,
                          km: range!.kmFor(candidate, soc),
                          active: candidate == mode,
                          ink: ink,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 14),
        Pressable(
          onTap: onBatteryTap,
          child: _BatteryCell(soc: soc, target: target, ink: ink),
        ),
      ],
    );
  }
}

class _ModeRangePill extends StatelessWidget {
  const _ModeRangePill({
    required this.mode,
    required this.km,
    required this.active,
    required this.ink,
  });

  final RideMode mode;
  final double km;
  final bool active;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: active ? 0.18 : 0.07),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        '${mode.label} ${km.toStringAsFixed(0)}',
        style: context.text.labelSmall!.copyWith(
          color: ink.withValues(alpha: active ? 0.95 : 0.62),
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _ChargeHero extends StatelessWidget {
  const _ChargeHero({
    super.key,
    required this.battery,
    required this.target,
    required this.ride,
    required this.ink,
  });

  final BatterySnapshot battery;
  final int target;
  final RideState ride;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final soc = battery.soc ?? 0;
    final live = ride.charging;
    final rate = live?.percentPerHour ?? 0;
    final minutes = ChargeEta.minutesToFull(soc, rate);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'CHARGE',
                style: context.text.labelSmall!.copyWith(
                  color: ink.withValues(alpha: 0.55),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
              ),
              const SizedBox(height: 2),
              ValueUnit(
                value: Fmt.decimal(soc, 0),
                unit: '%',
                valueStyle: context.text.displayLarge!.copyWith(
                  color: ink,
                  fontSize: 64,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
                unitStyle: context.text.titleLarge!.copyWith(
                  color: ink.withValues(alpha: 0.65),
                  fontWeight: FontWeight.w600,
                ),
                spacing: 5,
              ),
              const SizedBox(height: 4),
              Text(
                rate > 0
                    ? '+${rate.toStringAsFixed(0)}% per hour'
                    : 'Target $target%',
                style: context.text.bodySmall!.copyWith(
                  color: ink.withValues(alpha: 0.62),
                ),
              ),
              if (minutes != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    minutes <= 0
                        ? 'TARGET REACHED'
                        : '${Fmt.duration(minutes * 60)} TO FULL',
                    style: context.text.labelSmall!.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 14),
        _BatteryCell(soc: soc, target: target, ink: ink),
      ],
    );
  }
}

/// A friendly battery silhouette with a charge target notch.
class _BatteryCell extends StatelessWidget {
  const _BatteryCell({
    required this.soc,
    required this.target,
    required this.ink,
  });

  final double? soc;
  final int target;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final value = (soc ?? 0).clamp(0.0, 100.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 80,
          height: 112,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 62,
                height: 104,
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: ink.withValues(alpha: 0.42),
                    width: 2.5,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: AnimatedFractionallySizedBox(
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutCubic,
                          widthFactor: 1,
                          heightFactor: value / 100,
                          child: Container(
                            decoration: BoxDecoration(
                              color: ink.withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment(0, (1 - (target / 100)) * 2 - 1),
                        child: Container(
                          height: 2,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          color:
                              (value >= target ? const Color(0xFFFFF3EA) : ink)
                                  .withValues(alpha: 0.55),
                        ),
                      ),
                      Center(
                        child: Text(
                          soc == null ? '—' : '${value.round()}%',
                          style: context.text.titleMedium!.copyWith(
                            color: value > 55 ? const Color(0xFFFFF3EA) : ink,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                child: Container(
                  width: 24,
                  height: 8,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: 0.42),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(5),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'PACK',
          style: context.text.labelSmall!.copyWith(
            color: ink.withValues(alpha: 0.5),
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}

class _BottomStats extends StatelessWidget {
  const _BottomStats({
    required this.speed,
    required this.battery,
    required this.health,
    required this.odometer,
    required this.ink,
    this.onBatteryTap,
    this.onOdometerTap,
  });

  final double speed;
  final double? battery;
  final double? health;
  final double? odometer;
  final Color ink;
  final VoidCallback? onBatteryTap;
  final VoidCallback? onOdometerTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Stat(
              icon: Icons.speed,
              label: 'Speed',
              value: speed.round().toString(),
              unit: 'km/h',
              ink: ink,
            ),
          ),
          _Divider(ink: ink),
          Expanded(
            child: _Stat(
              icon: Icons.battery_5_bar,
              label: 'Battery',
              value: battery == null ? Fmt.none : Fmt.decimal(battery!, 0),
              unit: '%',
              ink: ink,
              onTap: onBatteryTap,
            ),
          ),
          _Divider(ink: ink),
          Expanded(
            child: _Stat(
              icon: Icons.favorite,
              label: 'Health',
              value: health == null ? Fmt.none : Fmt.decimal(health!, 0),
              unit: '%',
              ink: ink,
              onTap: onBatteryTap,
            ),
          ),
          _Divider(ink: ink),
          Expanded(
            child: _Stat(
              icon: Icons.straighten,
              label: 'Odometer',
              value: odometer == null ? Fmt.none : Fmt.decimal(odometer!, 0),
              unit: 'km',
              ink: ink,
              onTap: onOdometerTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.ink,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final Color ink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 12, color: ink.withValues(alpha: 0.45)),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall!.copyWith(
                    color: ink.withValues(alpha: 0.5),
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  style: context.text.titleLarge!.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: ink,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  unit,
                  style: context.text.labelSmall!.copyWith(
                    color: ink.withValues(alpha: 0.55),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Pressable(onTap: onTap, child: content);
  }
}

class _Divider extends StatelessWidget {
  const _Divider({required this.ink});
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 32, color: ink.withValues(alpha: 0.12));
  }
}

/// A loose route line drawn across the hero at very low contrast.
class _RoutePainter extends CustomPainter {
  const _RoutePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(-20, size.height * 0.78)
      ..cubicTo(
        size.width * 0.22,
        size.height * 0.62,
        size.width * 0.30,
        size.height * 0.94,
        size.width * 0.52,
        size.height * 0.76,
      )
      ..cubicTo(
        size.width * 0.72,
        size.height * 0.58,
        size.width * 0.82,
        size.height * 0.82,
        size.width + 20,
        size.height * 0.58,
      );
    canvas.drawPath(path, paint);

    final dot = Paint()..color = color.withValues(alpha: 0.14);
    canvas.drawCircle(Offset(size.width * 0.52, size.height * 0.76), 4, dot);
    canvas.drawCircle(
      Offset(size.width * 0.52, size.height * 0.76),
      10,
      Paint()..color = color.withValues(alpha: 0.05),
    );
  }

  @override
  bool shouldRepaint(_RoutePainter old) => old.color != color;
}
