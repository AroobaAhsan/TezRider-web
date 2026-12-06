import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/auth_controller.dart';
import '../theme/app_theme.dart';

/// Width from which the dashboards switch from the phone layout
/// (bottom bar) to the desktop layout (left navigation rail).
const double kWebBreakpoint = 900;

bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kWebBreakpoint;

/// Soft warm cream backdrop used behind desktop pages.
const Color kWebBg = Color(0xFFF3EDE1);

class WebNavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  const WebNavItem(this.icon, this.selectedIcon, this.label);
}

/// Curated expressive icon pairs per nav label.
const Map<String, List<IconData>> _kNavIcons = {
  'overview': [Icons.grid_view_outlined, Icons.grid_view_rounded],
  'dashboard': [Icons.grid_view_outlined, Icons.grid_view_rounded],
  'riders': [Icons.two_wheeler_outlined, Icons.two_wheeler_rounded],
  'vendors': [Icons.storefront_outlined, Icons.storefront_rounded],
  'customers': [Icons.people_alt_outlined, Icons.people_alt_rounded],
  'orders': [Icons.shopping_bag_outlined, Icons.shopping_bag_rounded],
  'disputes': [Icons.gavel_outlined, Icons.gavel_rounded],
  'products': [Icons.inventory_2_outlined, Icons.inventory_2_rounded],
  'finance': [Icons.account_balance_outlined, Icons.account_balance_rounded],
  'earnings': [Icons.payments_outlined, Icons.payments_rounded],
  'tailoring': [Icons.checkroom_outlined, Icons.checkroom_rounded],
  'profile': [Icons.tune_outlined, Icons.tune_rounded],
  'messages': [Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded],
};

/// Desktop shell inspired by modern multi-pane Dribbble dashboards:
/// slim dark slate-teal navigation rail (collapsible/expandable) on the left,
/// airy top bar with live status & profile chip, and main workspace on the right.
class WebShell extends StatefulWidget {
  final String title;
  final String subtitle;
  final List<WebNavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget child;
  final Map<int, int>? badges;
  final String? liveStatusText;
  final List<Widget>? headerActions;

  const WebShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.items,
    required this.index,
    required this.onSelect,
    required this.child,
    this.badges,
    this.liveStatusText,
    this.headerActions,
  });

  @override
  State<WebShell> createState() => _WebShellState();
}

class _WebShellState extends State<WebShell> {
  bool _expanded = false;

  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: kWebBg,
      padding: const EdgeInsets.all(14),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.bgLight,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDark.withValues(alpha: 0.08),
              blurRadius: 36,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            _rail(),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1460),
                  child: Column(
                    children: [
                      _topBar(),
                      Expanded(child: widget.child),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rail() {
    final w = _expanded ? 226.0 : 94.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: w,
      margin: const EdgeInsets.fromLTRB(12, 12, 0, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF144819), Color(0xFF1B5E20), Color(0xFF28732D)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: 0.24),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // Brand emblem + expand toggle
          Padding(
            padding: EdgeInsets.fromLTRB(_expanded ? 16 : 10, 18, _expanded ? 12 : 10, 14),
            child: _expanded
                ? Row(
                    children: [
                      _brandLogo(),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Colors.white.withValues(alpha: 0.62),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _collapseBtn(),
                    ],
                  )
                : Column(
                    children: [
                      _brandLogo(),
                      const SizedBox(height: 10),
                      _collapseBtn(),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(color: Colors.white.withValues(alpha: 0.10), height: 1),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (int i = 0; i < widget.items.length; i++) _railTile(i),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
            child: Tooltip(
              message: 'Log out',
              child: Material(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  hoverColor: AppColors.error.withValues(alpha: 0.25),
                  onTap: () => Get.find<AuthController>().logout(),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: _expanded ? 14 : 0,
                      vertical: 12,
                    ),
                    child: _expanded
                        ? const Row(
                            children: [
                              Icon(Icons.logout_rounded, color: Color(0xFFFFB4AB), size: 20),
                              SizedBox(width: 12),
                              Text(
                                'Log out',
                                style: TextStyle(
                                  color: Color(0xFFFFB4AB),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          )
                        : const Center(
                            child: Icon(Icons.logout_rounded, color: Color(0xFFFFB4AB), size: 20),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _brandLogo() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.white, Color(0xFFE3F5F5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(Icons.two_wheeler_rounded, color: AppColors.primaryDark, size: 23),
    );
  }

  Widget _collapseBtn() {
    return Tooltip(
      message: _expanded ? 'Compact rail' : 'Expand sidebar',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            _expanded ? Icons.keyboard_double_arrow_left_rounded : Icons.keyboard_double_arrow_right_rounded,
            color: Colors.white70,
            size: 17,
          ),
        ),
      ),
    );
  }

  Widget _railTile(int i) {
    final sel = i == widget.index;
    final it = widget.items[i];
    final pair = _kNavIcons[it.label.toLowerCase()];
    final icon = pair != null ? (sel ? pair[1] : pair[0]) : (sel ? it.selectedIcon : it.icon);
    final badgeCount = widget.badges?[i] ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Tooltip(
        message: _expanded ? '' : it.label,
        child: Material(
          color: sel ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            hoverColor: Colors.white.withValues(alpha: 0.10),
            onTap: () => widget.onSelect(i),
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: 20,
                          color: sel ? AppColors.primary : Colors.white.withValues(alpha: 0.78),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            it.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                              color: sel ? AppColors.primaryDark : Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                        if (badgeCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: sel ? AppColors.accent : AppColors.accent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$badgeCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: 21,
                              color: sel ? AppColors.primary : Colors.white.withValues(alpha: 0.80),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              it.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                                color: sel ? AppColors.primaryDark : Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                        ),
                        if (badgeCount > 0)
                          Positioned(
                            right: 6,
                            top: -2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: sel ? Colors.white : AppColors.primary,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                badgeCount > 99 ? '99+' : '$badgeCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    final now = DateTime.now();
    final date = '${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]} ${now.year}';
    final currentLabel =
        widget.index >= 0 && widget.index < widget.items.length
            ? widget.items[widget.index].label
            : widget.title;

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: 0.03),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    currentLabel,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (widget.liveStatusText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.pastelMint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            widget.liveStatusText!,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.pastelMintInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                date,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ],
          ),
          const Spacer(),
          if (widget.headerActions != null) ...[
            ...widget.headerActions!,
            const SizedBox(width: 10),
          ],
          Container(
            padding: const EdgeInsets.fromLTRB(6, 5, 14, 5),
            decoration: BoxDecoration(
              color: AppColors.bgLight,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.primary, AppColors.primaryLight],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.verified_user_rounded, size: 17, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
