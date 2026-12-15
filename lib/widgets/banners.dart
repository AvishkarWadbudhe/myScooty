import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'common.dart';

IconData maneuverIcon(Maneuver maneuver) => switch (maneuver) {
  Maneuver.slightLeft => Icons.turn_slight_left,
  Maneuver.left => Icons.turn_left,
  Maneuver.sharpLeft => Icons.turn_sharp_left,
  Maneuver.slightRight => Icons.turn_slight_right,
  Maneuver.right => Icons.turn_right,
  Maneuver.sharpRight => Icons.turn_sharp_right,
  Maneuver.uTurnLeft => Icons.u_turn_left,
  Maneuver.uTurnRight => Icons.u_turn_right,
  Maneuver.keepLeft || Maneuver.forkLeft => Icons.fork_left,
  Maneuver.keepRight || Maneuver.forkRight => Icons.fork_right,
  Maneuver.merge => Icons.merge,
  Maneuver.roundabout => Icons.roundabout_left,
  Maneuver.rampLeft => Icons.ramp_left,
  Maneuver.rampRight => Icons.ramp_right,
  Maneuver.straight => Icons.straight,
  Maneuver.destination => Icons.flag,
  Maneuver.ferry => Icons.directions_boat,
  Maneuver.wrongWay => Icons.wrong_location,
  _ => Icons.navigation,
};

String maneuverLabel(Maneuver maneuver) => switch (maneuver) {
  Maneuver.slightLeft => 'Slight left',
  Maneuver.left => 'Turn left',
  Maneuver.sharpLeft => 'Sharp left',
  Maneuver.slightRight => 'Slight right',
  Maneuver.right => 'Turn right',
  Maneuver.sharpRight => 'Sharp right',
  Maneuver.uTurnLeft || Maneuver.uTurnRight => 'Make a U-turn',
  Maneuver.keepLeft => 'Keep left',
  Maneuver.keepRight => 'Keep right',
  Maneuver.merge => 'Merge',
  Maneuver.roundabout => 'Take the roundabout',
  Maneuver.rampLeft || Maneuver.rampRight => 'Take the ramp',
  Maneuver.straight => 'Continue straight',
  Maneuver.destination => 'Arrive at destination',
  Maneuver.ferry => 'Take the ferry',
  Maneuver.wrongWay => 'Wrong way',
  _ => 'Follow the route',
};

/// The live navigation strip shown on Home and the top of Navigate.
class NavBanner extends StatelessWidget {
  const NavBanner({super.key, this.onTap, this.compact = false});

  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final nav = state.nav;
    if (!nav.active) return const SizedBox.shrink();
    final verdict = rangeVerdict((nav.remainingM ?? 0) / 1000, state.range?.km);
    final distance = nav.distanceM == null
        ? Fmt.none
        : Fmt.distance(nav.distanceM!);
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              context.colors.primaryContainer,
              Color.alphaBlend(
                context.colors.primary.withValues(alpha: 0.12),
                context.colors.surfaceContainer,
              ),
            ],
          ),
          borderRadius: BorderRadius.circular(AppShapes.card),
          border: Border.all(
            color: context.colors.primary.withValues(alpha: 0.38),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: context.colors.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                maneuverIcon(nav.maneuver),
                size: 32,
                color: context.colors.onPrimary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        distance.split(' ').first,
                        style: emphasized(
                          context.text.headlineMedium!.copyWith(
                            color: context.colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        distance.split(' ').last,
                        style: context.text.titleSmall!.copyWith(
                          color: context.colors.onPrimaryContainer.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          maneuverLabel(nav.maneuver),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall!.copyWith(
                            color: context.colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (nav.road != null && nav.road!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        'onto ${nav.road}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium!.copyWith(
                          color: context.colors.onPrimaryContainer.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                    ),
                  if (!compact) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (nav.remainingMin != null) '${nav.remainingMin} min',
                        if (nav.remainingM != null)
                          Fmt.distance(nav.remainingM!),
                        if (verdict != null && verdict.level != RangeLevel.ok)
                          verdict.label,
                      ].join(' · '),
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.onPrimaryContainer.withValues(
                          alpha: 0.75,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right,
                color: context.colors.onPrimaryContainer.withValues(alpha: 0.5),
              ),
          ],
        ),
      ),
    );
  }
}

class CallBanner extends StatelessWidget {
  const CallBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final call = state.call;
    if (!call.inCall) return const SizedBox.shrink();
    final ringing = call.phase == CallPhase.ringing;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          context.colors.tertiary.withValues(alpha: 0.16),
          context.colors.surfaceContainer,
        ),
        borderRadius: BorderRadius.circular(AppShapes.tile),
        border: Border.all(
          color: context.colors.tertiary.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          IconCircle(
            icon: ringing ? Icons.phone_in_talk : Icons.phone,
            background: context.colors.tertiary,
            color: context.colors.onTertiary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(call.name, style: context.text.titleMedium),
                Text(
                  ringing
                      ? 'Calling on the cluster'
                      : 'In call · ${Fmt.timer(call.durationS(state.now))}',
                  style: context.text.bodySmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (ringing) ...[
            _RoundButton(
              icon: Icons.call_end,
              background: context.colors.error,
              foreground: context.colors.onError,
              onTap: state.declineCall,
            ),
            const SizedBox(width: 6),
            _RoundButton(
              icon: Icons.call,
              background: context.semantic.success,
              foreground: context.colors.onPrimary,
              onTap: state.answerCall,
            ),
          ] else
            _RoundButton(
              icon: Icons.call_end,
              background: context.colors.error,
              foreground: context.colors.onError,
              onTap: state.endCall,
            ),
        ],
      ),
    );
  }
}

class MediaBanner extends StatelessWidget {
  const MediaBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final media = state.media;
    if (media == null) return const SizedBox.shrink();
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      onTap: () {},
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: context.colors.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.album,
              color: context.colors.onSecondaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  media.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                Text(
                  media.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: media.progressFraction,
                    minHeight: 3,
                    backgroundColor: context.colors.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: () => state.mediaAction('play_pause'),
            icon: Icon(
              media.playing ? Icons.pause_circle : Icons.play_circle,
              size: 34,
            ),
            color: context.colors.primary,
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: () => state.mediaAction('next'),
            icon: const Icon(Icons.skip_next),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Icon(icon, size: 20, color: foreground),
      ),
    );
  }
}

/// Real map preview for the parked location, with an illustrated fallback.
class ParkedMap extends StatelessWidget {
  const ParkedMap({super.key, this.height = 170, this.spot});

  final double height;
  final ParkedSpot? spot;

  @override
  Widget build(BuildContext context) {
    final spot = this.spot;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppShapes.card),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: spot == null
            ? _MapFallback(height: height)
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    _staticMapUrl(spot.lat, spot.lng),
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const _MapFallback();
                    },
                    errorBuilder: (context, error, stack) =>
                        const _MapFallback(),
                  ),
                  // Subtle top/bottom scrim so the pin and map read well.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x12000000),
                          Color(0x00000000),
                          Color(0x22000000),
                        ],
                        stops: [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, -0.18),
                    child: _Pin(color: context.colors.primary),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'OpenStreetMap',
                        style: context.text.labelSmall!.copyWith(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  static String _staticMapUrl(double lat, double lng) {
    final latStr = lat.toStringAsFixed(6);
    final lngStr = lng.toStringAsFixed(6);
    // Public OSM static map image (no API key). Centered on parked spot.
    return 'https://staticmap.openstreetmap.de/staticmap.php'
        '?center=$latStr,$lngStr'
        '&zoom=17'
        '&size=800x400'
        '&maptype=mapnik'
        '&markers=$latStr,$lngStr,red-pushpin';
  }
}

class _MapFallback extends StatelessWidget {
  const _MapFallback({this.height});
  final double? height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      color: context.colors.surfaceContainerHigh,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _StreetPainter(
              road: context.colors.surface,
              detail: context.colors.outlineVariant.withValues(alpha: 0.35),
              park: context.colors.primary.withValues(alpha: 0.10),
              water: context.colors.tertiary.withValues(alpha: 0.14),
            ),
          ),
          Align(
            alignment: const Alignment(0.08, -0.12),
            child: _Pin(color: context.colors.primary),
          ),
          Positioned(
            left: 12,
            bottom: 10,
            child: Text(
              'Map preview unavailable',
              style: context.text.labelSmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.4),
                blurRadius: 18,
                spreadRadius: 4,
              ),
            ],
          ),
          child: Icon(
            Icons.electric_scooter,
            size: 21,
            color: context.colors.onPrimary,
          ),
        ),
        Container(width: 2, height: 16, color: color.withValues(alpha: 0.5)),
        Container(
          width: 12,
          height: 4,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ],
    );
  }
}

class _StreetPainter extends CustomPainter {
  _StreetPainter({
    required this.road,
    required this.detail,
    required this.park,
    required this.water,
  });

  final Color road;
  final Color detail;
  final Color park;
  final Color water;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()..color = detail.withValues(alpha: 0.08);
    canvas.drawRect(Offset.zero & size, base);

    // A river sweeping through the lower right.
    final river = Path()
      ..moveTo(size.width * 0.72, size.height)
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.7,
        size.width * 0.9,
        size.height * 0.55,
        size.width,
        size.height * 0.5,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(river, Paint()..color = water);

    // Parks.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.06,
          size.height * 0.1,
          size.width * 0.26,
          size.height * 0.3,
        ),
        const Radius.circular(14),
      ),
      Paint()..color = park,
    );

    final street = Paint()
      ..color = road
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final minor = Paint()
      ..color = road.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;

    // Main roads.
    canvas.drawLine(
      Offset(-10, size.height * 0.66),
      Offset(size.width + 10, size.height * 0.58),
      street,
    );
    canvas.drawLine(
      Offset(size.width * 0.46, -10),
      Offset(size.width * 0.52, size.height + 10),
      street,
    );
    // Minor grid.
    for (var i = 0; i < 4; i++) {
      final y = size.height * (0.16 + i * 0.2);
      canvas.drawLine(Offset(-10, y), Offset(size.width * 0.44, y + 6), minor);
      final x = size.width * (0.16 + i * 0.2);
      canvas.drawLine(Offset(x, -10), Offset(x + 8, size.height * 0.55), minor);
    }
    // Street names as tiny marks.
    final label = TextPainter(
      text: TextSpan(
        text: 'Riverside Rd',
        style: TextStyle(
          color: detail.withValues(alpha: 0.9),
          fontSize: 8,
          letterSpacing: 0.4,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(size.width * 0.1, size.height * 0.6);
    canvas.rotate(-math.pi / 60);
    label.paint(canvas, Offset.zero);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StreetPainter old) => false;
}
