import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/ride_math.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// A compact filled line for explanation sheets and small trends.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.color,
    this.height = 48,
  });

  final List<double> values;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) return SizedBox(height: height);
    final accent = color ?? context.colors.primary;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _TrendPainter(
          values: values,
          line: accent,
          fill: accent.withValues(alpha: 0.14),
          strokeWidth: 2,
        ),
      ),
    );
  }
}

/// A labelled trend card used by Insights.
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.values,
    this.secondary,
    this.color,
    this.secondaryColor,
    this.height = 150,
    this.minY,
    this.maxY,
    this.yStep,
    this.showArea = true,
    this.unit,
  });

  final List<double> values;
  final List<double>? secondary;
  final Color? color;
  final Color? secondaryColor;
  final double height;
  final double? minY;
  final double? maxY;
  final double? yStep;
  final bool showArea;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final all = [...values, ...?secondary].where((v) => v.isFinite).toList();
    if (all.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'Not enough data yet',
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    var lo = minY ?? all.reduce(math.min);
    var hi = maxY ?? all.reduce(math.max);
    if ((hi - lo).abs() < 0.001) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.18;
    if (minY == null) lo -= pad;
    if (maxY == null) hi += pad;
    final accent = color ?? context.colors.primary;
    final second = secondaryColor ?? context.colors.tertiary;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _ChartPainter(
          values: values,
          secondary: secondary,
          minY: lo,
          maxY: hi,
          yStep: yStep,
          line: accent,
          secondLine: second,
          grid: context.colors.outlineVariant.withValues(alpha: 0.35),
          surface: context.colors.surfaceContainer,
          showArea: showArea,
          labelStyle: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          unit: unit,
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.values,
    required this.line,
    required this.fill,
    required this.strokeWidth,
  });

  final List<double> values;
  final Color line;
  final Color fill;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    final span = (hi - lo).abs() < 0.001 ? 1.0 : hi - lo;
    final path = Path();
    final area = Path();
    for (var i = 0; i < values.length; i++) {
      final x = i / (values.length - 1) * size.width;
      final y = size.height - (values[i] - lo) / span * (size.height - 4) - 2;
      if (i == 0) {
        path.moveTo(x, y);
        area.moveTo(x, size.height);
        area.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        area.lineTo(x, y);
      }
    }
    area.lineTo(size.width, size.height);
    area.close();
    canvas.drawPath(area, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.values != values || old.line != line || old.fill != fill;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.values,
    required this.secondary,
    required this.minY,
    required this.maxY,
    required this.yStep,
    required this.line,
    required this.secondLine,
    required this.grid,
    required this.surface,
    required this.showArea,
    required this.labelStyle,
    required this.unit,
  });

  final List<double> values;
  final List<double>? secondary;
  final double minY;
  final double maxY;
  final double? yStep;
  final Color line;
  final Color secondLine;
  final Color grid;
  final Color surface;
  final bool showArea;
  final TextStyle labelStyle;
  final String? unit;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 34.0;
    const right = 6.0;
    const top = 10.0;
    const bottom = 18.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    if (plot.width <= 1 || plot.height <= 1) return;

    final span = maxY - minY;
    double xFor(int i, int count) => plot.left + i / (count - 1) * plot.width;
    double yFor(double value) =>
        plot.bottom - ((value - minY) / span).clamp(0.0, 1.0) * plot.height;

    // Horizontal grid lines (or a fixed step).
    final steps = yStep != null ? (span / yStep!).ceil() : 4;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= steps; i++) {
      final value = minY + span * i / steps;
      final y = yFor(value);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final label = yStep != null ? value.toStringAsFixed(0) : _compact(value);
      final tp = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: left - 4);
      tp.paint(canvas, Offset(left - 4 - tp.width, y - tp.height / 2));
    }

    void drawSeries(List<double> series, Color color, {bool area = false}) {
      if (series.length < 2) {
        if (series.length == 1) {
          canvas.drawCircle(
            Offset(plot.left, yFor(series.first)),
            2.5,
            Paint()..color = color,
          );
        }
        return;
      }
      final path = Path();
      for (var i = 0; i < series.length; i++) {
        final x = xFor(i, series.length);
        final y = yFor(series[i]);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      if (area && showArea) {
        final fill = Path.from(path)
          ..lineTo(plot.right, plot.bottom)
          ..lineTo(plot.left, plot.bottom)
          ..close();
        canvas.drawPath(
          fill,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0.22),
                color.withValues(alpha: 0.01),
              ],
            ).createShader(plot),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    drawSeries(values, line, area: true);
    if (secondary != null) drawSeries(secondary!, secondLine);
  }

  String _compact(double value) {
    if (value.abs() >= 100) return value.toStringAsFixed(0);
    if (value.abs() >= 10) return value.toStringAsFixed(0);
    return value.toStringAsFixed(1);
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.values != values ||
      old.secondary != secondary ||
      old.line != line ||
      old.minY != minY ||
      old.maxY != maxY;
}

/// A small route thumbnail for the ride list: polyline, start dot and end flag.
class RouteThumbnail extends StatelessWidget {
  const RouteThumbnail({
    super.key,
    required this.track,
    this.size = 64,
    this.background,
    this.color,
    this.strokeWidth = 2.4,
    this.showMarkers = true,
  });

  final List<GeoPoint> track;
  final double size;
  final Color? background;
  final Color? color;
  final double strokeWidth;
  final bool showMarkers;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(context.isDark ? 16 : 16),
      child: Container(
        width: size,
        height: size,
        color: background ?? context.colors.surfaceContainerHigh,
        child: CustomPaint(
          painter: RoutePainter(
            track: track,
            color: color ?? context.colors.primary,
            startColor: context.colors.onSurface,
            strokeWidth: strokeWidth,
            showMarkers: showMarkers,
          ),
        ),
      ),
    );
  }
}

extension on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

class RoutePainter extends CustomPainter {
  RoutePainter({
    required this.track,
    required this.color,
    required this.startColor,
    this.strokeWidth = 2.4,
    this.showMarkers = true,
    this.gridColor,
  });

  final List<GeoPoint> track;
  final Color color;
  final Color startColor;
  final double strokeWidth;
  final bool showMarkers;
  final Color? gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = TrackBounds.of(track);
    if (bounds == null) return;
    const inset = 10.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(1, size.width - inset * 2),
      math.max(1, size.height - inset * 2),
    );
    // Keep the aspect ratio square so the route is not stretched.
    final latSpan = bounds.maxLat - bounds.minLat;
    final lngSpan = bounds.maxLng - bounds.minLng;
    final span = math.max(latSpan, lngSpan);
    final dx = (span - lngSpan) / 2;
    final dy = (span - latSpan) / 2;
    Offset project(GeoPoint p) {
      final x = (p.lng - bounds.minLng + dx) / span;
      final y = 1 - (p.lat - bounds.minLat + dy) / span;
      return Offset(rect.left + x * rect.width, rect.top + y * rect.height);
    }

    if (gridColor != null) {
      final grid = Paint()
        ..color = gridColor!
        ..strokeWidth = 1;
      for (var i = 1; i < 4; i++) {
        final t = i / 4;
        canvas.drawLine(
          Offset(rect.left, rect.top + rect.height * t),
          Offset(rect.right, rect.top + rect.height * t),
          grid,
        );
        canvas.drawLine(
          Offset(rect.left + rect.width * t, rect.top),
          Offset(rect.left + rect.width * t, rect.bottom),
          grid,
        );
      }
    }

    if (track.length >= 2) {
      final path = Path()
        ..moveTo(project(track.first).dx, project(track.first).dy);
      for (var i = 1; i < track.length; i++) {
        final p = project(track[i]);
        path.lineTo(p.dx, p.dy);
      }
      // Soft underlay for contrast.
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth + 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    if (!showMarkers) return;
    final start = project(track.first);
    final end = project(track.last);
    canvas.drawCircle(
      start,
      5.2,
      Paint()..color = color.withValues(alpha: 0.2),
    );
    canvas.drawCircle(start, 3.2, Paint()..color = startColor);
    canvas.drawCircle(end, 5.2, Paint()..color = color.withValues(alpha: 0.2));
    canvas.drawCircle(end, 3.4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(RoutePainter old) =>
      old.track != track ||
      old.color != color ||
      old.strokeWidth != strokeWidth;
}

/// A speed-over-time chart for ride detail.
class SpeedChart extends StatelessWidget {
  const SpeedChart({super.key, required this.speeds, this.height = 120});

  final List<double> speeds;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (speeds.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'No speed samples',
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final maxSpeed = math.max(1.0, speeds.reduce(math.max) + 6);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SpeedPainter(
          speeds: speeds,
          maxSpeed: maxSpeed,
          line: context.colors.primary,
          grid: context.colors.outlineVariant.withValues(alpha: 0.3),
          labelStyle: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _SpeedPainter extends CustomPainter {
  _SpeedPainter({
    required this.speeds,
    required this.maxSpeed,
    required this.line,
    required this.grid,
    required this.labelStyle,
  });

  final List<double> speeds;
  final double maxSpeed;
  final Color line;
  final Color grid;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 28.0;
    const bottom = 16.0;
    const top = 8.0;
    final plot = Rect.fromLTRB(left, top, size.width, size.height - bottom);
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = plot.top + plot.height * i / 2;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final value = (maxSpeed * (1 - i / 2));
      final tp = TextPainter(
        text: TextSpan(text: value.toStringAsFixed(0), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left - tp.width - 6, y - tp.height / 2));
    }
    final step = math.max(1, (speeds.length / 90).ceil());
    final path = Path();
    final fill = Path()..moveTo(plot.left, plot.bottom);
    for (var i = 0; i < speeds.length; i += step) {
      final x = plot.left + i / (speeds.length - 1) * plot.width;
      final y =
          plot.bottom - (speeds[i] / maxSpeed).clamp(0.0, 1.0) * plot.height;
      if (i == 0) {
        path.moveTo(x, y);
        fill.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    fill
      ..lineTo(plot.right, plot.bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.20), line.withValues(alpha: 0.01)],
        ).createShader(plot),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SpeedPainter old) => old.speeds != speeds;
}
