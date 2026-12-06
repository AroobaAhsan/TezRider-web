import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'engaging_ui.dart';

/// Data point for trend/bar charts.
/// Default axis / tooltip label: "1.2k" above 1000, whole number otherwise.
String _formatChartValue(double v, String Function(double)? custom) {
  if (custom != null) return custom(v);
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
  return v.toStringAsFixed(0);
}

class ChartPoint {
  final String label;
  final double value;
  final String? tooltip;
  const ChartPoint(this.label, this.value, {this.tooltip});
}

/// Segment for multi-slice donut charts.
class DonutSegment {
  final String label;
  final double value;
  final Color color;
  final IconData? icon;
  const DonutSegment(this.label, this.value, this.color, {this.icon});
}

/// Smooth Bezier area + line chart with dashed grid, gradient fill, and hover
/// tooltip pill. Zero third-party chart dependencies.
class SmoothAreaChart extends StatefulWidget {
  final List<ChartPoint> points;
  final Color color;
  final double height;
  final String Function(double)? formatValue;

  const SmoothAreaChart({
    super.key,
    required this.points,
    this.color = AppColors.primary,
    this.height = 200,
    this.formatValue,
  });

  @override
  State<SmoothAreaChart> createState() => _SmoothAreaChartState();
}

class _SmoothAreaChartState extends State<SmoothAreaChart> {
  int? _hoverIdx;

  String _fmt(double v) => _formatChartValue(v, widget.formatValue);

  void _updateHover(Offset localPos, double width) {
    if (widget.points.isEmpty) return;
    const leftPad = 42.0;
    const rightPad = 14.0;
    final usable = (width - leftPad - rightPad).clamp(1.0, double.infinity);
    final rel = (localPos.dx - leftPad).clamp(0.0, usable);
    final step = widget.points.length <= 1 ? usable : usable / (widget.points.length - 1);
    final idx = (rel / step).round().clamp(0, widget.points.length - 1);
    if (_hoverIdx != idx) setState(() => _hoverIdx = idx);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const Center(
          child: Text('No chart data yet', style: TextStyle(color: AppColors.textHint, fontSize: 12)),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final active = _hoverIdx != null && _hoverIdx! < widget.points.length ? widget.points[_hoverIdx!] : null;
        return MouseRegion(
          onHover: (e) => _updateHover(e.localPosition, w),
          onExit: (_) => setState(() => _hoverIdx = null),
          child: GestureDetector(
            onTapDown: (d) => _updateHover(d.localPosition, w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (active != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.primaryDark, borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        active.tooltip ?? '${active.label}: ${_fmt(active.value)}',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 28),
                SizedBox(
                  height: widget.height - 28,
                  child: CustomPaint(
                    size: Size(w, widget.height - 28),
                    painter: _AreaChartPainter(
                      points: widget.points,
                      color: widget.color,
                      hoverIndex: _hoverIdx,
                      formatY: _fmt,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AreaChartPainter extends CustomPainter {
  final List<ChartPoint> points;
  final Color color;
  final int? hoverIndex;
  final String Function(double) formatY;

  _AreaChartPainter({required this.points, required this.color, required this.hoverIndex, required this.formatY});

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 42.0;
    const rightPad = 14.0;
    const topPad = 10.0;
    const bottomPad = 26.0;

    final chartW = (size.width - leftPad - rightPad).clamp(1.0, double.infinity);
    final chartH = (size.height - topPad - bottomPad).clamp(1.0, double.infinity);

    final rawMax = points.fold<double>(0, (m, p) => p.value > m ? p.value : m);
    final maxVal = rawMax <= 0 ? 4.0 : rawMax * 1.18;

    // Horizontal dashed grid + Y labels
    final gridPaint = Paint()
      ..color = AppColors.divider
      ..strokeWidth = 1;
    const rows = 4;
    for (var r = 0; r <= rows; r++) {
      final y = topPad + chartH * (r / rows);
      for (double dx = leftPad; dx < size.width - rightPad; dx += 7) {
        canvas.drawLine(Offset(dx, y), Offset(math.min(dx + 4, size.width - rightPad), y), gridPaint);
      }
      final val = maxVal * (1 - r / rows);
      final tp = TextPainter(
        text: TextSpan(
          text: formatY(val),
          style: const TextStyle(color: AppColors.textHint, fontSize: 10, fontWeight: FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    // Coordinates
    final coords = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = points.length <= 1 ? leftPad + chartW / 2 : leftPad + (i / (points.length - 1)) * chartW;
      final norm = (points[i].value / maxVal).clamp(0.0, 1.0);
      final y = topPad + chartH * (1 - norm);
      coords.add(Offset(x, y));
    }

    // Smooth path
    final linePath = Path();
    for (var i = 0; i < coords.length; i++) {
      if (i == 0) {
        linePath.moveTo(coords[i].dx, coords[i].dy);
      } else {
        final prev = coords[i - 1];
        final curr = coords[i];
        final ctrlX = (prev.dx + curr.dx) / 2;
        linePath.cubicTo(ctrlX, prev.dy, ctrlX, curr.dy, curr.dx, curr.dy);
      }
    }

    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, topPad + chartH)
      ..lineTo(coords.first.dx, topPad + chartH)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0.02)],
      ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, linePaint);

    // X-axis labels (thin out if many)
    final labelStep = points.length > 10 ? (points.length / 6).ceil() : 1;
    for (var i = 0; i < points.length; i++) {
      if (i % labelStep == 0 || i == points.length - 1) {
        final tp = TextPainter(
          text: TextSpan(
            text: points[i].label,
            style: TextStyle(
              color: hoverIndex == i ? color : AppColors.textSecondary,
              fontSize: 10,
              fontWeight: hoverIndex == i ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final lx = (coords[i].dx - tp.width / 2).clamp(leftPad, size.width - tp.width);
        tp.paint(canvas, Offset(lx, topPad + chartH + 8));
      }
    }

    // Hover guide & dots
    if (hoverIndex != null && hoverIndex! < coords.length) {
      final c = coords[hoverIndex!];
      canvas.drawLine(
        Offset(c.dx, topPad),
        Offset(c.dx, topPad + chartH),
        Paint()
          ..color = color.withValues(alpha: 0.30)
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(c, 7, Paint()..color = color.withValues(alpha: 0.22));
      canvas.drawCircle(c, 4.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        c,
        4.5,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    } else {
      for (final c in coords) {
        canvas.drawCircle(c, 3.2, Paint()..color = Colors.white);
        canvas.drawCircle(
          c,
          3.2,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AreaChartPainter old) =>
      old.points != points || old.color != color || old.hoverIndex != hoverIndex;
}

/// Capsule bar chart with soft background tracks and hover tooltips.
class RoundedBarChart extends StatefulWidget {
  final List<ChartPoint> points;
  final Color color;
  final double height;
  final String Function(double)? formatValue;

  const RoundedBarChart({
    super.key,
    required this.points,
    this.color = AppColors.primary,
    this.height = 180,
    this.formatValue,
  });

  @override
  State<RoundedBarChart> createState() => _RoundedBarChartState();
}

class _RoundedBarChartState extends State<RoundedBarChart> {
  int? _hoverIdx;

  String _fmt(double v) => _formatChartValue(v, widget.formatValue);

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const Center(
          child: Text('No data available', style: TextStyle(color: AppColors.textHint, fontSize: 12)),
        ),
      );
    }

    final maxV = widget.points.fold<double>(0, (m, p) => p.value > m ? p.value : m);

    return SizedBox(
      height: widget.height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < widget.points.length; i++)
            Expanded(
              child: MouseRegion(
                onEnter: (_) => setState(() => _hoverIdx = i),
                onExit: (_) => setState(() => _hoverIdx = null),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 140),
                        opacity: _hoverIdx == i || widget.points[i].value > 0 ? 1 : 0.4,
                        child: Text(
                          widget.points[i].value == 0 ? '0' : _fmt(widget.points[i].value),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: _hoverIdx == i ? FontWeight.w800 : FontWeight.w600,
                            color: _hoverIdx == i ? widget.color : AppColors.textHint,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, c) {
                            final trackH = c.maxHeight;
                            final ratio = maxV <= 0 ? 0.0 : (widget.points[i].value / maxV).clamp(0.0, 1.0);
                            final barH = widget.points[i].value <= 0 ? 6.0 : (trackH * ratio).clamp(10.0, trackH);
                            final isHov = _hoverIdx == i;
                            return Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                width: 18,
                                height: trackH,
                                decoration: BoxDecoration(
                                  color: AppColors.bgSection,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOutCubic,
                                    width: 18,
                                    height: barH,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: isHov
                                            ? [AppColors.accent, widget.color]
                                            : [widget.color.withValues(alpha: 0.78), widget.color],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.points[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: _hoverIdx == i ? FontWeight.w800 : FontWeight.w600,
                          color: _hoverIdx == i ? AppColors.textPrimary : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pastel circular donut gauge card — inspired by the bottom-left reference UI
/// (ring progress card with centered percentage & title).
class DonutGaugeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final double progress; // 0.0 to 1.0
  final String? centerLabel;
  final Color color;
  final Color? tintBackground;
  final IconData? icon;
  final VoidCallback? onTap;

  const DonutGaugeCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.progress,
    this.centerLabel,
    required this.color,
    this.tintBackground,
    this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (progress.clamp(0.0, 1.0) * 100).round();
    return PortalSurfaceCard(
      onTap: onTap,
      backgroundColor: tintBackground ?? Colors.white,
      padding: const EdgeInsets.all(16),
      radius: 22,
      child: Row(
        children: [
          SizedBox(
            width: 68,
            height: 68,
            child: CustomPaint(
              painter: _RingGaugePainter(progress: progress.clamp(0.0, 1.0), color: color),
              child: Center(
                child: Text(
                  centerLabel ?? '$pct%',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (icon != null) EngagingIconBadge(icon: icon!, color: color, size: 36, iconSize: 17, circle: true),
        ],
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  final double progress;
  final Color color;
  _RingGaugePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const strokeW = 7.5;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeW) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW,
    );

    if (progress > 0) {
      final arcPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter old) => old.progress != progress || old.color != color;
}

/// Multi-segment donut chart with center total KPI and clean legend.
class MultiSegmentDonutChart extends StatefulWidget {
  final List<DonutSegment> segments;
  final String centerValue;
  final String centerLabel;
  final double size;
  final double? percentageDenominator;

  const MultiSegmentDonutChart({
    super.key,
    required this.segments,
    required this.centerValue,
    required this.centerLabel,
    this.size = 152,
    this.percentageDenominator,
  });

  @override
  State<MultiSegmentDonutChart> createState() => _MultiSegmentDonutChartState();
}

class _MultiSegmentDonutChartState extends State<MultiSegmentDonutChart> {
  int? _activeIdx;

  @override
  Widget build(BuildContext context) {
    final total = widget.segments.fold<double>(0, (s, e) => s + e.value);
    final pctDenom = (widget.percentageDenominator != null && widget.percentageDenominator! > 0)
        ? widget.percentageDenominator!
        : total;

    final donut = SizedBox(
      width: widget.size,
      height: widget.size,
      child: CustomPaint(
        painter: _MultiDonutPainter(segments: widget.segments, total: total, activeIdx: _activeIdx),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _activeIdx != null && _activeIdx! < widget.segments.length
                    ? widget.segments[_activeIdx!].value.toStringAsFixed(0)
                    : widget.centerValue,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              Text(
                _activeIdx != null && _activeIdx! < widget.segments.length
                    ? widget.segments[_activeIdx!].label
                    : widget.centerLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );

    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < widget.segments.length; i++)
          MouseRegion(
            onEnter: (_) => setState(() => _activeIdx = i),
            onExit: (_) => setState(() => _activeIdx = null),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _activeIdx == i ? widget.segments[i].color.withValues(alpha: 0.10) : AppColors.bgLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: widget.segments[i].color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.segments[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                  ),
                  Text(
                    widget.segments[i].value.toStringAsFixed(0),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: widget.segments[i].color),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    pctDenom <= 0 ? '0%' : '${((widget.segments[i].value / pctDenom) * 100).round()}%',
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textHint, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    // Narrow cards (phone / side columns): legend goes under the ring
    // instead of being squeezed next to it.
    return LayoutBuilder(
      builder: (context, c) {
        final sideBySide = !c.hasBoundedWidth || c.maxWidth >= widget.size + 18 + 170;
        if (sideBySide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              donut,
              const SizedBox(width: 18),
              Expanded(child: legend),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: donut),
            const SizedBox(height: 16),
            legend,
          ],
        );
      },
    );
  }
}

class _MultiDonutPainter extends CustomPainter {
  final List<DonutSegment> segments;
  final double total;
  final int? activeIdx;

  _MultiDonutPainter({required this.segments, required this.total, required this.activeIdx});

  @override
  void paint(Canvas canvas, Size size) {
    const strokeW = 15.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeW - 8) / 2;

    if (total <= 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = AppColors.bgSection
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW,
      );
      return;
    }

    var start = -math.pi / 2;
    final nonZero = segments.where((s) => s.value > 0).length;
    final gap = nonZero > 1 ? 0.05 : 0.0;

    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      if (s.value <= 0) continue;
      final sweep = (s.value / total) * (2 * math.pi) - gap;
      if (sweep <= 0) continue;
      final isActive = activeIdx == i;
      final paint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = isActive ? strokeW + 3 : strokeW
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start + gap / 2, sweep, false, paint);
      start += sweep + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _MultiDonutPainter old) =>
      old.segments != segments || old.total != total || old.activeIdx != activeIdx;
}
