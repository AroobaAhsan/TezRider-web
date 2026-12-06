import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Soft rounded white surface card with subtle border and hover elevation.
class PortalSurfaceCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;
  final double radius;

  const PortalSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.radius = 22,
  });

  @override
  State<PortalSurfaceCard> createState() => _PortalSurfaceCardState();
}

class _PortalSurfaceCardState extends State<PortalSurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      transform: interactive && _hovered
          ? (Matrix4.identity()..translateByDouble(0.0, -2.0, 0.0, 1.0))
          : Matrix4.identity(),
      padding: widget.padding,
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? Colors.white,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: interactive && _hovered
              ? AppColors.primary.withValues(alpha: 0.28)
              : (widget.borderColor ?? AppColors.cardBorder),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark
                .withValues(alpha: interactive && _hovered ? 0.08 : 0.04),
            blurRadius: interactive && _hovered ? 24 : 16,
            offset: Offset(0, interactive && _hovered ? 8 : 5),
          ),
        ],
      ),
      child: widget.child,
    );

    if (!interactive) return box;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: box,
      ),
    );
  }
}

/// Layered pastel icon badge with subtle gradient, crisp border, and optional
/// mini corner badge or live dot — inspired by modern Dribbble UI icons.
class EngagingIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final bool circle;
  final IconData? cornerIcon;
  final bool showPulseDot;

  const EngagingIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
    this.iconSize = 21,
    this.circle = false,
    this.cornerIcon,
    this.showPulseDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circle ? null : BorderRadius.circular(size * 0.32),
            gradient: LinearGradient(
              colors: [
                color.withValues(alpha: 0.17),
                color.withValues(alpha: 0.08),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: color.withValues(alpha: 0.20), width: 1),
          ),
          child: Center(
            child: Icon(icon, color: color, size: iconSize),
          ),
        ),
        if (cornerIcon != null)
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: size * 0.42,
              height: size * 0.42,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.25)),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.2),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Icon(cornerIcon, size: size * 0.23, color: color),
            ),
          ),
        if (showPulseDot)
          Positioned(
            right: -1,
            top: -1,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppColors.success,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.8),
              ),
            ),
          ),
      ],
    );
  }
}

/// Circular quick action button with label underneath (matches the Call /
/// Message / Video / More circular icon buttons in the reference dashboard).
class QuickCircleAction extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final String? badge;

  const QuickCircleAction({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.badge,
  });

  @override
  State<QuickCircleAction> createState() => _QuickCircleActionState();
}

class _QuickCircleActionState extends State<QuickCircleAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 50,
                  height: 50,
                  transform: _hovered
                      ? (Matrix4.identity()..scaleByDouble(1.06, 1.06, 1.0, 1.0))
                      : Matrix4.identity(),
                  transformAlignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hovered
                        ? widget.color
                        : widget.color.withValues(alpha: 0.12),
                    border: Border.all(
                      color: widget.color.withValues(alpha: 0.22),
                    ),
                    boxShadow: _hovered
                        ? [
                            BoxShadow(
                              color: widget.color.withValues(alpha: 0.25),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    widget.icon,
                    size: 21,
                    color: _hovered ? Colors.white : widget.color,
                  ),
                ),
                if (widget.badge != null && widget.badge!.isNotEmpty)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(
                        widget.badge!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modern KPI metric card with engaging icon badge, value, optional delta pill,
/// and subtle mini sparkline.
class MetricStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? pillText;
  final List<double>? sparkline;
  final VoidCallback? onTap;
  final IconData? cornerIcon;

  const MetricStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.pillText,
    this.sparkline,
    this.onTap,
    this.cornerIcon,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Narrow cards (phones, small windows, 4-col grid on mid-size screens)
      // get tighter padding/sizes so nothing overflows.
      final compact = c.maxWidth.isFinite && c.maxWidth < 190;
      final showSpark = sparkline != null &&
          sparkline!.length >= 2 &&
          (!c.maxWidth.isFinite || c.maxWidth >= 150);
      return PortalSurfaceCard(
      onTap: onTap,
      padding: EdgeInsets.all(compact ? 12 : 18),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              EngagingIconBadge(
                icon: icon,
                color: color,
                size: compact ? 36 : 42,
                iconSize: compact ? 18 : 20,
                cornerIcon: cornerIcon,
              ),
              const SizedBox(width: 6),
              const Spacer(),
              if (pillText != null)
                Flexible(
                  flex: 4,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 6 : 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        pillText!,
                        maxLines: 1,
                        style: TextStyle(
                          color: color,
                          fontSize: compact ? 9 : 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: compact ? 10 : 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: compact ? 19 : 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (showSpark)
                SizedBox(
                  width: compact ? 44 : 58,
                  height: 28,
                  child: CustomPaint(
                    painter: _MiniSparkPainter(sparkline!, color),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    });
  }
}

class _MiniSparkPainter extends CustomPainter {
  final List<double> data;
  final Color color;
  _MiniSparkPainter(this.data, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = data.reduce((a, b) => a > b ? a : b);
    final minV = data.reduce((a, b) => a < b ? a : b);
    final span = (maxV - minV) == 0 ? 1.0 : (maxV - minV);

    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final x = (i / (data.length - 1)) * size.width;
      final norm = (data[i] - minV) / span;
      final y = size.height - 4 - norm * (size.height - 8);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        final prevX = ((i - 1) / (data.length - 1)) * size.width;
        final prevNorm = (data[i - 1] - minV) / span;
        final prevY = size.height - 4 - prevNorm * (size.height - 8);
        final midX = (prevX + x) / 2;
        path.cubicTo(midX, prevY, midX, y, x, y);
      }
    }

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _MiniSparkPainter old) =>
      old.data != data || old.color != color;
}

/// Clean status pill with tiny indicator dot.
class StatusPillBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusPillBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ] else ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: color,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Section header with icon badge, title, subtitle, and optional trailing widget.
class PortalSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final Widget? trailing;

  const PortalSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    this.color = AppColors.primary,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        EngagingIconBadge(
          icon: icon,
          color: color,
          size: 38,
          iconSize: 18,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
