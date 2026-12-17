import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// The Home hero: an EV cockpit card that puts range first, then the live
/// battery dial and the numbers that matter at a glance.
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
    final surfaces = context.surfaces;
    final ink = surfaces.onAccent;

    final (label, icon) = switch (drive) {
      DriveState.charging => ('CHARGING', Icons.bolt),
      DriveState.drive => ('ON THE ROAD', Icons.near_me),
      DriveState.standby => ('READY', Icons.power_settings_new),
      _ => ('PARKED', Icons.local_parking),
    };

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: surfaces.accent,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.30),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: surfaces.glow.withValues(alpha: 0.55),
            blurRadius: 38,
            offset: const Offset(0, 18),
          ),
          BoxShadow(
            color: ink.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _CockpitPainter(ink: ink)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  label: label,
                  icon: icon,
                  mode: state.rideMode,
                  linked: state.linkLive,
                  ink: ink,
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
                const SizedBox(height: 8),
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

class _Header extends StatelessWidget {
  const _Header({
    required this.label,
    required this.icon,
    required this.mode,
    required this.linked,
    required this.ink,
  });

  final String label;
  final IconData icon;
  final RideMode mode;
  final bool linked;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.26),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: Colors.white.withValues(alpha: 0.42)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ink,
                  boxShadow: [
                    BoxShadow(
                      color: ink.withValues(alpha: 0.45),
                      blurRadius: 6,
                      spreadRadius: 1.5,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(icon, size: 13, color: ink),
              const SizedBox(width: 5),
              Text(
                label,
                style: context.text.labelSmall!.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: ink.withValues(alpha: 0.06)),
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
                      '${mode.label} · ${mode.topSpeedKmh} km/h',
                      style: context.text.labelSmall!.copyWith(
                        color: ink.withValues(alpha: 0.84),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: linked
                ? Colors.white.withValues(alpha: 0.30)
                : ink.withValues(alpha: 0.08),
            border: Border.all(
              color: linked
                  ? Colors.white.withValues(alpha: 0.5)
                  : ink.withValues(alpha: 0.08),
            ),
          ),
          child: Icon(
            linked ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
            size: 15,
            color: ink.withValues(alpha: linked ? 0.9 : 0.45),
          ),
        ),
      ],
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bolt_rounded,
                      size: 14,
                      color: ink.withValues(alpha: 0.7),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'RANGE',
                      style: context.text.labelSmall!.copyWith(
                        color: ink.withValues(alpha: 0.62),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                ValueUnit(
                  value: range == null ? Fmt.none : Fmt.decimal(range!.km, 0),
                  unit: 'km',
                  valueStyle: context.text.displayLarge!.copyWith(
                    color: ink,
                    fontSize: 68,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -2,
                  ),
                  unitStyle: context.text.titleLarge!.copyWith(
                    color: ink.withValues(alpha: 0.68),
                    fontWeight: FontWeight.w700,
                  ),
                  spacing: 6,
                ),
                const SizedBox(height: 4),
                Text(
                  note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall!.copyWith(
                    color: ink.withValues(alpha: 0.66),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (soc != null && range != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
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
        const SizedBox(width: 10),
        Pressable(
          onTap: onBatteryTap,
          child: _PackDials(
            front: battery.front.soc,
            rear: battery.rear.soc,
            target: target,
            ink: ink,
          ),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: active
            ? ink.withValues(alpha: 0.90)
            : Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: active
              ? ink.withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.30),
        ),
      ),
      child: Text(
        '${mode.label} ${km.toStringAsFixed(0)}',
        style: context.text.labelSmall!.copyWith(
          color: active ? Colors.white : ink.withValues(alpha: 0.78),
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.battery_charging_full_rounded,
                    size: 14,
                    color: ink.withValues(alpha: 0.7),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    'CHARGE',
                    style: context.text.labelSmall!.copyWith(
                      color: ink.withValues(alpha: 0.62),
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.6,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              ValueUnit(
                value: Fmt.decimal(soc, 0),
                unit: '%',
                valueStyle: context.text.displayLarge!.copyWith(
                  color: ink,
                  fontSize: 68,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2,
                ),
                unitStyle: context.text.titleLarge!.copyWith(
                  color: ink.withValues(alpha: 0.68),
                  fontWeight: FontWeight.w700,
                ),
                spacing: 5,
              ),
              const SizedBox(height: 4),
              Text(
                rate > 0
                    ? '+${rate.toStringAsFixed(0)}% per hour'
                    : 'Target $target%',
                style: context.text.bodySmall!.copyWith(
                  color: ink.withValues(alpha: 0.66),
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (minutes != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.34),
                    ),
                  ),
                  child: Text(
                    minutes <= 0
                        ? 'TARGET REACHED'
                        : '${Fmt.duration(minutes * 60)} TO FULL',
                    style: context.text.labelSmall!.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        _PackDials(
          front: battery.front.soc,
          rear: battery.rear.soc,
          target: target,
          ink: ink,
        ),
      ],
    );
  }
}

/// Two separate dials so the front and rear packs can be read at a glance.
class _PackDials extends StatelessWidget {
  const _PackDials({
    required this.front,
    required this.rear,
    required this.target,
    required this.ink,
  });

  final double? front;
  final double? rear;
  final int target;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 136,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _PackDial(label: 'FRONT', soc: front, target: target, ink: ink),
          _PackDial(label: 'REAR', soc: rear, target: target, ink: ink),
        ],
      ),
    );
  }
}

class _PackDial extends StatelessWidget {
  const _PackDial({
    required this.label,
    required this.soc,
    required this.target,
    required this.ink,
  });

  final String label;
  final double? soc;
  final int target;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final value = ((soc ?? 0) / 100).clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 64,
          height: 64,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, animated, _) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _DialPainter(
                        value: animated,
                        target: (target / 100).clamp(0.0, 1.0),
                        ink: ink,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        soc == null ? '—' : (animated * 100).round().toString(),
                        style: context.text.titleMedium!.copyWith(
                          color: ink,
                          fontSize: 18,
                          height: 1,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (soc != null) ...[
                        const SizedBox(width: 1),
                        Text(
                          '%',
                          style: context.text.labelSmall!.copyWith(
                            color: ink.withValues(alpha: 0.62),
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: context.text.labelSmall!.copyWith(
            color: ink.withValues(alpha: 0.62),
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.value,
    required this.target,
    required this.ink,
  });

  final double value;
  final double target;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final stroke = (size.shortestSide * 0.072).clamp(4.0, 10.0);
    final radius = size.shortestSide / 2 - stroke * 0.90;
    final discRadius = radius - stroke * 0.95;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Inner glass disc.
    canvas.drawCircle(
      center,
      discRadius,
      Paint()..color = Colors.white.withValues(alpha: 0.20),
    );
    canvas.drawCircle(
      center,
      discRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = Colors.white.withValues(alpha: 0.34),
    );

    // Track.
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = ink.withValues(alpha: 0.14),
    );

    // Progress arc.
    if (value > 0) {
      final progress = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = ink;
      canvas.drawArc(rect, start, sweep * value, false, progress);
    }

    // Charge target notch.
    final angle = start + sweep * target;
    final inner = Offset(
      center.dx + (radius - stroke * 0.55) * math.cos(angle),
      center.dy + (radius - stroke * 0.55) * math.sin(angle),
    );
    final outer = Offset(
      center.dx + (radius + stroke * 0.80) * math.cos(angle),
      center.dy + (radius + stroke * 0.80) * math.sin(angle),
    );
    canvas.drawLine(
      inner,
      outer,
      Paint()
        ..color = ink.withValues(alpha: 0.68)
        ..strokeWidth = (stroke * 0.30).clamp(1.4, 2.6)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.value != value || old.target != target || old.ink != ink;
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
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: Icons.speed,
            label: 'Speed',
            value: speed.round().toString(),
            unit: 'km/h',
            ink: ink,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _StatTile(
            icon: Icons.battery_5_bar,
            label: 'Battery',
            value: battery == null ? Fmt.none : Fmt.decimal(battery!, 0),
            unit: '%',
            ink: ink,
            onTap: onBatteryTap,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _StatTile(
            icon: Icons.favorite,
            label: 'Health',
            value: health == null ? Fmt.none : Fmt.decimal(health!, 0),
            unit: '%',
            ink: ink,
            onTap: onBatteryTap,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _StatTile(
            icon: Icons.straighten,
            label: 'Odometer',
            value: odometer == null ? Fmt.none : Fmt.decimal(odometer!, 0),
            unit: 'km',
            ink: ink,
            onTap: onOdometerTap,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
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
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Icon(icon, size: 11, color: ink.withValues(alpha: 0.78)),
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall!.copyWith(
                    color: ink.withValues(alpha: 0.64),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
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
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: ink,
                    height: 1,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  unit,
                  style: context.text.labelSmall!.copyWith(
                    color: ink.withValues(alpha: 0.62),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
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

/// Faint tech grid, concentric halo rings and a route thread behind the hero.
class _CockpitPainter extends CustomPainter {
  const _CockpitPainter({required this.ink});
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = ink.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    for (var i = 1; i < 7; i++) {
      final x = size.width * i / 7;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var i = 1; i < 9; i++) {
      final y = size.height * i / 9;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = ink.withValues(alpha: 0.055);
    final haloCenter = Offset(size.width * 0.84, size.height * 0.42);
    for (final radius in [78.0, 112.0, 152.0, 196.0]) {
      canvas.drawCircle(haloCenter, radius, halo);
    }

    final route = Paint()
      ..color = ink.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(-20, size.height * 0.80)
      ..cubicTo(
        size.width * 0.20,
        size.height * 0.66,
        size.width * 0.32,
        size.height * 0.94,
        size.width * 0.54,
        size.height * 0.78,
      )
      ..cubicTo(
        size.width * 0.74,
        size.height * 0.62,
        size.width * 0.82,
        size.height * 0.84,
        size.width + 20,
        size.height * 0.60,
      );
    canvas.drawPath(path, route);

    final dot = Paint()..color = ink.withValues(alpha: 0.10);
    canvas.drawCircle(Offset(size.width * 0.54, size.height * 0.78), 4, dot);
    canvas.drawCircle(
      Offset(size.width * 0.54, size.height * 0.78),
      10,
      Paint()..color = ink.withValues(alpha: 0.04),
    );
  }

  @override
  bool shouldRepaint(_CockpitPainter old) => old.ink != ink;
}
