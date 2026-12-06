import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';

import '../routes/app_routes.dart';
import '../services/financial_service.dart';
import '../theme/app_theme.dart';

part 'landing/landing_widgets.dart';

/// Starting Pre-Login Landing Page for TezRider Web Portal.
///
/// Mirrors the clean bento + route-hero + dark-stats + interactive-feature +
/// 01-04 timeline + Admin/Vendor split layout using TezRider's consistent
/// Forest Green (`AppColors.primary` / `primaryDark`), Ivory (`AppColors.bgLight`),
/// Mint (`AppColors.primarySurface`), Warm Accent (`AppColors.accent`), and
/// Admin Blue (`AppColors.roleAdmin`) design tokens.
class WebLandingScreen extends StatefulWidget {
  const WebLandingScreen({super.key});

  @override
  State<WebLandingScreen> createState() => _WebLandingScreenState();
}

class _WebLandingScreenState extends State<WebLandingScreen> {
  final _scrollCtrl = ScrollController();
  final _servicesKey = GlobalKey();
  final _featuresKey = GlobalKey();
  final _howItWorksKey = GlobalKey();
  final _portalsKey = GlobalKey();

  LandingStats _stats = const LandingStats();
  bool _statsLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLiveStats();
  }

  Future<void> _loadLiveStats() async {
    final live = await FinancialService.loadPublicLandingStats();
    if (mounted) {
      setState(() {
        _stats = live;
        _statsLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      alignment: 0.08,
    );
  }

  void _openLogin([String? role]) {
    Get.toNamed(AppRoutes.login, arguments: role);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 1020;
    final medium = width >= 720;
    final hPad = wide ? 48.0 : (medium ? 28.0 : 18.0);

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      body: Column(
        children: [
          _buildNavbar(wide: wide, medium: medium, hPad: hPad),
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollCtrl,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeroSection(wide: wide, hPad: hPad),
                      _buildStatsRibbon(wide: wide, medium: medium, hPad: hPad),
                      _buildServicesBento(
                        wide: wide,
                        medium: medium,
                        hPad: hPad,
                      ),
                      _buildFeaturesSection(
                        wide: wide,
                        medium: medium,
                        hPad: hPad,
                      ),
                      _buildHowItWorks(wide: wide, medium: medium, hPad: hPad),
                      _buildPortalsSplit(wide: wide, hPad: hPad),
                      _buildFooter(wide: wide, hPad: hPad),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavbar({
    required bool wide,
    required bool medium,
    required double hPad,
  }) {
    return Container(
      height: 74,
      padding: EdgeInsets.symmetric(horizontal: hPad),
      decoration: BoxDecoration(
        color: AppColors.bgLight.withValues(alpha: 0.96),
        border: Border(
          bottom: BorderSide(
            color: AppColors.primaryDark.withValues(alpha: 0.10),
          ),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1224),
          child: Row(
            children: [
              // Shield brand badge
              ClipPath(
                clipper: _ShieldClipper(),
                child: Container(
                  width: 36,
                  height: 40,
                  color: AppColors.primaryDark,
                  child: const Center(
                    child: Icon(
                      Icons.bolt_rounded,
                      color: AppColors.accent,
                      size: 20,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                fit: FlexFit.loose,
                child: Text(
                  medium ? 'TezRider Portal' : 'TezRider',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: medium ? 18 : 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (medium) ...[
                const SizedBox(width: 36),
                _navLink('Services', () => _scrollTo(_servicesKey)),
                const SizedBox(width: 24),
                _navLink('Features', () => _scrollTo(_featuresKey)),
                const SizedBox(width: 24),
                _navLink('How It Works', () => _scrollTo(_howItWorksKey)),
                const SizedBox(width: 24),
                _navLink('Portals', () => _scrollTo(_portalsKey)),
              ],
              const Spacer(),
              if (medium) ...[
                TextButton(
                  onPressed: () => _openLogin(),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  child: const Text(
                    'Sign In',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              ElevatedButton(
                onPressed: () => _openLogin(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: Size(medium ? 124 : 0, medium ? 44 : 40),
                  elevation: 0,
                  padding: EdgeInsets.symmetric(
                    horizontal: medium ? 20 : 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  medium ? 'Get Started' : 'Sign In',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navLink(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            color: AppColors.textPrimary.withValues(alpha: 0.72),
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildHeroSection({required bool wide, required double hPad}) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.primarySurface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.16),
            ),
          ),
          child: const Text(
            '⚡ Fast Hyperlocal Logistics',
            style: TextStyle(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(height: 22),
        Text(
          'Delivered.',
          style: GoogleFonts.poppins(
            fontSize: wide ? 76 : 48,
            height: 0.96,
            fontWeight: FontWeight.w800,
            letterSpacing: -2.0,
            color: AppColors.primaryDark,
          ),
        ),
        Stack(
          alignment: Alignment.bottomLeft,
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: wide ? 8 : 4,
              child: Container(
                height: wide ? 14 : 10,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.38),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
            Text(
              'On Time.',
              style: GoogleFonts.poppins(
                fontSize: wide ? 76 : 48,
                height: 1.0,
                fontWeight: FontWeight.w800,
                letterSpacing: -2.0,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Text(
            'Intelligent batching and real-time tracking for food, pharmacy, groceries, tailoring, and custom retail.',
            style: TextStyle(
              fontSize: 16.5,
              height: 1.55,
              color: AppColors.textPrimary.withValues(alpha: 0.72),
            ),
          ),
        ),
        const SizedBox(height: 30),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton(
              onPressed: () => _openLogin(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                foregroundColor: AppColors.bgLight,
                minimumSize: const Size(180, 50),
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 15,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'Open Web Portal →',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
            OutlinedButton(
              onPressed: () => _scrollTo(_howItWorksKey),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryDark,
                side: BorderSide(
                  color: AppColors.primaryDark.withValues(alpha: 0.28),
                  width: 1.3,
                ),
                minimumSize: const Size(148, 50),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 15,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'How It Works',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _trustPill('✓ Verified CNIC Riders'),
            _trustPill('❄ Cold-Chain Safe'),
            _trustPill('🔐 6-Digit OTP Handover'),
          ],
        ),
      ],
    );

    final routePanel = Container(
      height: wide ? 440 : 350,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFD5ECD9), AppColors.primarySurface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.14)),
        boxShadow: AppShadow.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _RouteMapPainter())),
          // Delivery vehicle badge on the road
          Center(
            child: Transform.translate(
              offset: const Offset(-10, -14),
              child: Container(
                width: 118,
                height: 66,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryDark.withValues(alpha: 0.22),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        width: 38,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryDark,
                          borderRadius: BorderRadius.only(
                            topRight: Radius.circular(14),
                            bottomLeft: Radius.circular(10),
                          ),
                        ),
                        child: const Icon(
                          Icons.two_wheeler_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 14,
                      top: 14,
                      child: Text(
                        'TEZ',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 14,
                      top: 34,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accentSurface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'LIVE',
                          style: TextStyle(
                            color: AppColors.accent,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Positioned(bottom: -8, left: 16, child: _wheelDot()),
                    Positioned(bottom: -8, right: 16, child: _wheelDot()),
                  ],
                ),
              ),
            ),
          ),
          // Origin pill
          Positioned(
            left: 24,
            bottom: 28,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 7, 16, 7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                boxShadow: AppShadow.soft,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.primaryDark,
                    child: Text(
                      'A',
                      style: TextStyle(
                        color: AppColors.primarySurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Gulberg Mart',
                    style: TextStyle(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Destination pill
          Positioned(
            right: 24,
            top: 26,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 7, 16, 7),
              decoration: BoxDecoration(
                color: AppColors.primaryDark,
                borderRadius: BorderRadius.circular(999),
                boxShadow: AppShadow.soft,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.accent,
                    child: Text(
                      'B',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Sector F-7/2',
                    style: TextStyle(
                      color: AppColors.bgLight,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ETA card
          Positioned(
            right: 24,
            bottom: 26,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: AppShadow.soft,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'ETA',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: AppColors.textPrimary.withValues(alpha: 0.50),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '14 mins',
                    style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, wide ? 54 : 30, hPad, 52),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: left),
                const SizedBox(width: 44),
                Expanded(child: routePanel),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [left, const SizedBox(height: 30), routePanel],
            ),
    );
  }

  Widget _wheelDot() {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.accent, width: 3.5),
      ),
    );
  }

  Widget _trustPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.primaryDark.withValues(alpha: 0.10),
        ),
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

  Widget _buildStatsRibbon({
    required bool wide,
    required bool medium,
    required double hPad,
  }) {
    final items = [
      (
        _statsLoading ? '...' : _stats.deliveriesDisplay,
        _stats.deliveriesLabel,
        true,
      ),
      (
        _statsLoading ? '...' : _stats.fulfillmentDisplay,
        'On-Time Fulfillment',
        false,
      ),
      (
        _statsLoading ? '...' : _stats.avgTimeDisplay,
        _stats.avgTimeLabel,
        false,
      ),
      (
        _statsLoading ? '...' : _stats.partnerStoresDisplay,
        'Partner Stores',
        false,
      ),
    ];

    return Container(
      margin: EdgeInsets.symmetric(horizontal: hPad),
      padding: EdgeInsets.symmetric(
        horizontal: wide ? 24 : 20,
        vertical: wide ? 32 : 24,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: AppShadow.floating,
      ),
      child: medium
          ? IntrinsicHeight(
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    Expanded(
                      child: _statTile(items[i].$1, items[i].$2, items[i].$3),
                    ),
                    if (i < items.length - 1)
                      VerticalDivider(
                        color: AppColors.bgLight.withValues(alpha: 0.14),
                        thickness: 1,
                        width: 24,
                      ),
                  ],
                ],
              ),
            )
          : Wrap(
              spacing: 20,
              runSpacing: 18,
              children: items
                  .map(
                    (it) => SizedBox(
                      width: 140,
                      child: _statTile(it.$1, it.$2, it.$3),
                    ),
                  )
                  .toList(),
            ),
    );
  }

  Widget _statTile(String value, String label, bool highlight) {
    final isCompactText = value.length > 9;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: isCompactText ? 20 : 32,
              fontWeight: FontWeight.w800,
              color: highlight ? AppColors.accentLight : AppColors.bgLight,
              letterSpacing: isCompactText ? -0.2 : -0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              color: AppColors.bgLight.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }

  Widget _serviceImage(
    String assetPath, {
    required IconData fallbackIcon,
    required Color fallbackBg,
    required Color fallbackIconColor,
  }) {
    return Image.asset(
      assetPath,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => Container(
        color: fallbackBg,
        alignment: Alignment.center,
        child: Icon(fallbackIcon, color: fallbackIconColor, size: 42),
      ),
    );
  }

  Widget _buildServicesBento({
    required bool wide,
    required bool medium,
    required double hPad,
  }) {
    final foodSub = _stats.foodStores > 0
        ? 'Hot-bag batching from ${_stats.foodStores} partner kitchens & restaurants.'
        : 'Hot-bag batching from partner kitchens & restaurants.';

    final foodCard = Container(
      height: wide ? 420 : 280,
      decoration: BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.circular(24),
        boxShadow: AppShadow.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _serviceImage(
            'assets/images/service_food.jpg',
            fallbackIcon: Icons.restaurant_rounded,
            fallbackBg: AppColors.primaryDark,
            fallbackIconColor: AppColors.accentLight,
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primaryDark.withValues(alpha: 0.18),
                  AppColors.primaryDark.withValues(alpha: 0.62),
                  AppColors.primaryDark.withValues(alpha: 0.94),
                ],
                stops: const [0.0, 0.48, 1.0],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          Positioned(
            left: 28,
            right: 28,
            bottom: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'MOST POPULAR',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Food & Dining',
                  style: GoogleFonts.poppins(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: AppColors.bgLight,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  foodSub,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.bgLight.withValues(alpha: 0.88),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final pharmacyCard = Container(
      height: wide ? 202 : null,
      constraints: wide ? null : const BoxConstraints(minHeight: 150),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: AppShadow.soft,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: wide ? 170 : (medium ? 114 : 92),
              height: wide ? double.infinity : 118,
              child: _serviceImage(
                'assets/images/service_pharmacy.jpg',
                fallbackIcon: Icons.local_pharmacy_rounded,
                fallbackBg: AppColors.pastelSky,
                fallbackIconColor: AppColors.info,
              ),
            ),
          ),
          SizedBox(width: medium ? 20 : 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Pharmacy & Health',
                  style: GoogleFonts.poppins(
                    fontSize: medium ? 20 : 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Prescription-verified, cold-chain sealed deliveries with pharmacist review.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: AppColors.textPrimary.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final parcelCard = Container(
      height: 202,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: AppShadow.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: medium ? 92 : 80,
              width: double.infinity,
              child: _serviceImage(
                'assets/images/service_courier.jpg',
                fallbackIcon: Icons.inventory_2_rounded,
                fallbackBg: AppColors.primarySurface,
                fallbackIconColor: AppColors.primary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Parcel Courier',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Same-city verified doorstep pickup.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textPrimary.withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final tailoringCard = Container(
      height: 202,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primarySurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.16)),
        boxShadow: AppShadow.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: medium ? 92 : 80,
              width: double.infinity,
              child: _serviceImage(
                'assets/images/service_tailoring.jpg',
                fallbackIcon: Icons.content_cut_rounded,
                fallbackBg: AppColors.primaryDark,
                fallbackIconColor: AppColors.accentLight,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tailoring & Retail',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Custom stitching, thrift, gifts & more.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryDark.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      key: _servicesKey,
      padding: EdgeInsets.fromLTRB(hPad, 84, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'One fleet. Every errand.',
            style: GoogleFonts.poppins(
              fontSize: wide ? 36 : 28,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 28),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: foodCard),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    children: [
                      pharmacyCard,
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: parcelCard),
                          const SizedBox(width: 16),
                          Expanded(child: tailoringCard),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                foodCard,
                const SizedBox(height: 16),
                pharmacyCard,
                const SizedBox(height: 16),
                if (medium)
                  Row(
                    children: [
                      Expanded(child: parcelCard),
                      const SizedBox(width: 16),
                      Expanded(child: tailoringCard),
                    ],
                  )
                else ...[
                  parcelCard,
                  const SizedBox(height: 16),
                  tailoringCard,
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildFeaturesSection({
    required bool wide,
    required bool medium,
    required double hPad,
  }) {
    final cards = [
      _HoverFeatureCard(
        title: 'Automated Dispatch',
        subtitle: 'Nearest verified rider assigned in seconds.',
        progress: 0.36,
      ),
      _HoverFeatureCard(
        title: 'Secure OTP Handover',
        subtitle: 'Six digits close every delivery securely.',
        otpDigits: const ['4', '7', '9', '·', '·', '·'],
      ),
      _HoverFeatureCard(
        title: 'Doorstep Fulfillment',
        subtitle: 'Live GPS + timestamped photo proof at every gate.',
        progress: 0.72,
      ),
      _HoverFeatureCard(
        title: 'Promo Coupons',
        subtitle: 'Save more on every order with special offers and rewards for loyal customers.',
        dark: true,
        highlightStat: '15% OFF',
        highlightSub: 'Offers',
      ),
    ];

    return Container(
      key: _featuresKey,
      padding: EdgeInsets.fromLTRB(hPad, 84, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Built for the last mile.',
            style: GoogleFonts.poppins(
              fontSize: wide ? 36 : 28,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 28),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  Expanded(child: cards[i]),
                  if (i < cards.length - 1) const SizedBox(width: 16),
                ],
              ],
            )
          else if (medium)
            Column(
              children: [
                Row(
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 16),
                    Expanded(child: cards[1]),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: cards[2]),
                    const SizedBox(width: 16),
                    Expanded(child: cards[3]),
                  ],
                ),
              ],
            )
          else
            Column(
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  cards[i],
                  if (i < cards.length - 1) const SizedBox(height: 14),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildHowItWorks({
    required bool wide,
    required bool medium,
    required double hPad,
  }) {
    const steps = [
      (
        '01',
        'Order Placement',
        'Customer confirms COD order from app or cart.',
        true,
      ),
      (
        '02',
        'Merchant Prep',
        'Vendor accepts & prepares order for pickup.',
        false,
      ),
      (
        '03',
        'Smart Dispatch',
        'Nearest CNIC-verified rider auto-assigned.',
        false,
      ),
      (
        '04',
        'Secure Handoff',
        'Photo proof + 6-digit email OTP verification.',
        false,
      ),
    ];

    return Container(
      key: _howItWorksKey,
      padding: EdgeInsets.fromLTRB(hPad, 84, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How it works',
            style: GoogleFonts.poppins(
              fontSize: wide ? 36 : 28,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 36),
          if (medium)
            Stack(
              children: [
                Positioned(
                  top: 20,
                  left: 24,
                  right: 24,
                  child: Container(
                    height: 2,
                    color: AppColors.primaryDark.withValues(alpha: 0.14),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < steps.length; i++) ...[
                      Expanded(child: _stepNode(steps[i])),
                      if (i < steps.length - 1) const SizedBox(width: 24),
                    ],
                  ],
                ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  _stepNode(steps[i]),
                  if (i < steps.length - 1) const SizedBox(height: 18),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _stepNode((String, String, String, bool) s) {
    final isFirst = s.$4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: isFirst ? AppColors.accent : AppColors.primaryDark,
            shape: BoxShape.circle,
            boxShadow: AppShadow.soft,
          ),
          child: Center(
            child: Text(
              s.$1,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: isFirst ? Colors.white : AppColors.primarySurface,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.$2,
          style: GoogleFonts.poppins(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.primaryDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          s.$3,
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            color: AppColors.textPrimary.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }

  Widget _buildPortalsSplit({required bool wide, required double hPad}) {
    final adminCard = Container(
      padding: EdgeInsets.all(wide ? 38 : 26),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0E294B), Color(0xFF163A69), AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.roleAdmin.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              'ADMIN PORTAL',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Admin Control Center',
            style: GoogleFonts.poppins(
              fontSize: wide ? 28 : 24,
              fontWeight: FontWeight.w800,
              color: AppColors.bgLight,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _DarkChip('Fleet verification'),
              _DarkChip('Disputes'),
              _DarkChip('Live analytics'),
            ],
          ),
          const SizedBox(height: 36),
          ElevatedButton(
            onPressed: () => _openLogin('admin'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.roleAdmin,
              foregroundColor: Colors.white,
              minimumSize: const Size(165, 48),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text(
              'Enter Admin →',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
        ],
      ),
    );

    final vendorCard = Container(
      padding: EdgeInsets.all(wide ? 38 : 26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: AppShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.accentSurface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              'VENDOR SUITE',
              style: TextStyle(
                color: AppColors.accent,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Vendor Merchant Suite',
            style: GoogleFonts.poppins(
              fontSize: wide ? 28 : 24,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _LightChip('Catalog'),
              _LightChip('Prescription review'),
              _LightChip('Earnings'),
            ],
          ),
          const SizedBox(height: 36),
          ElevatedButton(
            onPressed: () => _openLogin('vendor'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.bgLight,
              minimumSize: const Size(170, 48),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text(
              'Enter Vendor →',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
        ],
      ),
    );

    return Container(
      key: _portalsKey,
      padding: EdgeInsets.fromLTRB(hPad, 84, hPad, 72),
      child: wide
          ? Row(
              children: [
                Expanded(child: adminCard),
                const SizedBox(width: 18),
                Expanded(child: vendorCard),
              ],
            )
          : Column(
              children: [adminCard, const SizedBox(height: 18), vendorCard],
            ),
    );
  }

  Widget _buildFooter({required bool wide, required double hPad}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 22),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.primaryDark.withValues(alpha: 0.10)),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 24,
        runSpacing: 12,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 24,
            runSpacing: 8,
            children: [
              Text(
                'TezRider',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                  fontSize: 15,
                ),
              ),
              const _OperationalBeacon(),
              Text(
                '© 2026 TezRider Logistics',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 0,
            children: [
              TextButton(
                onPressed: () => _openLogin('vendor'),
                child: const Text(
                  'Vendor login',
                  style: TextStyle(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              TextButton(
                onPressed: () => _openLogin('admin'),
                child: const Text(
                  'Admin login',
                  style: TextStyle(
                    color: AppColors.roleAdmin,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
