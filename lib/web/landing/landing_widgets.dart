part of '../web_landing_screen.dart';

// Small private widgets and painters used only by the landing page.

class _DarkChip extends StatelessWidget {
  final String text;
  const _DarkChip(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.32)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _LightChip extends StatelessWidget {
  final String text;
  const _LightChip(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primarySurface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.primaryDark,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _HoverFeatureCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final double? progress;
  final List<String>? otpDigits;
  final bool dark;
  final String? highlightStat;
  final String? highlightSub;

  const _HoverFeatureCard({
    required this.title,
    required this.subtitle,
    this.progress,
    this.otpDigits,
    this.dark = false,
    this.highlightStat,
    this.highlightSub,
  });

  @override
  State<_HoverFeatureCard> createState() => _HoverFeatureCardState();
}

class _HoverFeatureCardState extends State<_HoverFeatureCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.dark ? AppColors.primaryDark : Colors.white;
    final titleColor = widget.dark ? AppColors.accentLight : AppColors.primaryDark;
    final subColor = widget.dark
        ? AppColors.bgLight.withValues(alpha: 0.75)
        : AppColors.textPrimary.withValues(alpha: 0.65);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        transform: Matrix4.translationValues(0, _hovered ? -5 : 0, 0),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(24),
          border: widget.dark ? null : Border.all(color: AppColors.cardBorder),
          boxShadow: _hovered ? AppShadow.card : AppShadow.soft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: GoogleFonts.poppins(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.subtitle,
              style: TextStyle(fontSize: 13.5, height: 1.45, color: subColor),
            ),
            if (widget.progress != null) ...[
              const SizedBox(height: 24),
              LayoutBuilder(
                builder: (context, constraints) {
                  final targetFraction = _hovered ? 1.0 : widget.progress!;
                  return Container(
                    height: 6,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.primaryDark.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.centerLeft,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutCubic,
                      width: constraints.maxWidth * targetFraction,
                      height: 6,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  );
                },
              ),
            ],
            if (widget.otpDigits != null) ...[
              const SizedBox(height: 20),
              Row(
                children: widget.otpDigits!.map((d) {
                  final filled = d != '·';
                  return Expanded(
                    child: Container(
                      height: 30,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        color: filled
                            ? AppColors.primarySurface
                            : AppColors.primaryDark.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          d,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            if (widget.highlightStat != null) ...[
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    widget.highlightStat!,
                    style: GoogleFonts.poppins(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bgLight,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      widget.highlightSub ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.bgLight.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OperationalBeacon extends StatefulWidget {
  const _OperationalBeacon();

  @override
  State<_OperationalBeacon> createState() => _OperationalBeaconState();
}

class _OperationalBeaconState extends State<_OperationalBeacon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeTransition(
          opacity: Tween<double>(begin: 0.35, end: 1.0).animate(_ctrl),
          child: Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppColors.success,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 8),
        const Text(
          'Systems Operational',
          style: TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}

class _ShieldClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(size.width * 0.5, 0)
      ..lineTo(size.width, size.height * 0.15)
      ..lineTo(size.width, size.height * 0.60)
      ..lineTo(size.width * 0.5, size.height)
      ..lineTo(0, size.height * 0.60)
      ..lineTo(0, size.height * 0.15)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _RouteMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final roadPath = Path()
      ..moveTo(-20, size.height * 0.90)
      ..cubicTo(
        size.width * 0.27,
        size.height * 0.86,
        size.width * 0.29,
        size.height * 0.52,
        size.width * 0.54,
        size.height * 0.50,
      )
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.48,
        size.width * 0.84,
        size.height * 0.20,
        size.width + 20,
        size.height * 0.13,
      );

    final roadPaint = Paint()
      ..color = AppColors.primaryDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 54
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(roadPath, roadPaint);

    final dashPaint = Paint()
      ..color = AppColors.accentLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    for (final PathMetric metric in roadPath.computeMetrics()) {
      double distance = 0;
      const double dashLen = 14;
      const double gapLen = 12;
      while (distance < metric.length) {
        final next = (distance + dashLen).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), dashPaint);
        distance += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
