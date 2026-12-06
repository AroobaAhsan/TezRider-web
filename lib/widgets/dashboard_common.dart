import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../theme/app_theme.dart';

/// Building blocks shared by the admin and vendor dashboards.

/// Dark green gradient of the dashboard hero banners and profile header.
const LinearGradient kDashboardHeroGradient = LinearGradient(
  colors: [Color(0xFF144819), Color(0xFF1B5E20), Color(0xFF2E7D32)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Decoration of the big green banner at the top of each dashboard.
BoxDecoration dashboardHeroDecoration() => BoxDecoration(
      gradient: kDashboardHeroGradient,
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryDark.withValues(alpha: 0.22),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    );

/// "Welcome back" toast shown shortly after a dashboard opens.
void showDashboardWelcome(State state, {required String message, required IconData icon}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Future.delayed(const Duration(milliseconds: 500), () {
      if (state.mounted) {
        Get.snackbar(
          'Welcome back',
          message,
          duration: const Duration(seconds: 2),
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.white,
          colorText: AppColors.textPrimary,
          margin: const EdgeInsets.all(16),
          borderRadius: 16,
          boxShadows: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.14),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
          icon: Icon(icon, color: AppColors.primary),
        );
      }
    });
  });
}

/// Small bordered square icon button used in the web header bar.
class HeaderIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  const HeaderIconButton({super.key, required this.tooltip, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.bgLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Icon(icon, size: 19, color: AppColors.primary),
        ),
      ),
    );
  }
}

/// Lays [children] out in equal-width columns: 4 on wide screens, 2 otherwise.
class ResponsiveCardGrid extends StatelessWidget {
  final bool wide;
  final List<Widget> children;
  const ResponsiveCardGrid({super.key, required this.wide, required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 12.0;
        final cols = wide ? 4 : 2;
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: children.map((e) => SizedBox(width: w, child: e)).toList(),
        );
      },
    );
  }
}

/// Translucent pill with an icon and caps label, shown on the hero banners.
class HeroBadgePill extends StatelessWidget {
  final IconData icon;
  final String label;
  const HeroBadgePill({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFF7BF1A8), size: 14),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// White rounded bar at the bottom of the narrow (mobile) layout.
class DashboardBottomNav extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  final Widget child;
  const DashboardBottomNav({super.key, required this.padding, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(child: Padding(padding: padding, child: child)),
    );
  }
}

/// One item of [DashboardBottomNav]: an icon that grows a label when selected.
class BottomNavPill extends StatelessWidget {
  final bool selected;
  final IconData activeIcon;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final EdgeInsetsGeometry? margin;
  final double horizontalPadding;
  final double labelGap;
  final double fontSize;

  const BottomNavPill({
    super.key,
    required this.selected,
    required this.activeIcon,
    required this.icon,
    required this.label,
    required this.onTap,
    this.margin,
    this.horizontalPadding = 14,
    this.labelGap = 7,
    this.fontSize = 12,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        margin: margin,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySurface : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(
              selected ? activeIcon : icon,
              color: selected ? AppColors.primary : AppColors.textHint,
              size: 21,
            ),
            if (selected) ...[
              SizedBox(width: labelGap),
              Text(
                label,
                style: TextStyle(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w700,
                  fontSize: fontSize,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small on/off chip used to switch chart modes (Orders / PKR, 7D / 30D ...).
class ChartToggleChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final double horizontalPadding;

  const ChartToggleChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.horizontalPadding = 10,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 5),
        decoration: BoxDecoration(
          color: active ? AppColors.primaryDark : AppColors.bgLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? AppColors.primaryDark : AppColors.cardBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
