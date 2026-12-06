import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// ============================================================
/// DESIGN SYSTEM — TezRider Portal
/// Forest Green + Warm Cream marketplace visual language.
/// Purely visual tokens (colors/type/spacing/component themes).
/// ============================================================

class AppColors {
  // ---- Brand (Forest Green matching TezRider app) ----
  static const primary = Color(0xFF1B5E20);
  static const primaryDark = Color(0xFF124116);
  static const primaryLight = Color(0xFF2E7D32);
  static const primarySurface = Color(0xFFE6F2E8);

  // Warm orange accent matching Vendor & Featured highlights.
  static const accent = Color(0xFFFF7A00);
  static const accentLight = Color(0xFFFFA347);
  static const accentSurface = Color(0xFFFFF1E5);

  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFE11D48);
  static const info = Color(0xFF2563EB);

  // Warm cream / ivory canvas & crisp white cards
  static const bgLight = Color(0xFFFAF6EE);
  static const bgCard = Color(0xFFFFFFFF);
  static const bgSection = Color(0xFFF2EDE3);
  static const cardBorder = Color(0xFFEBE4D8);

  // Pastel icon & bento card accents
  static const pastelLavender = Color(0xFFF1EDFA);
  static const pastelLavenderInk = Color(0xFF7C5DFA);
  static const pastelMint = Color(0xFFE6F4EA);
  static const pastelMintInk = Color(0xFF1B5E20);
  static const pastelPeach = Color(0xFFFFEFE3);
  static const pastelPeachInk = Color(0xFFFF7A00);
  static const pastelSky = Color(0xFFE8F1FE);
  static const pastelSkyInk = Color(0xFF2563EB);
  static const pastelRose = Color(0xFFFDECEF);
  static const pastelRoseInk = Color(0xFFE11D48);

  // Deep navy-charcoal text matching reference app headings
  static const textPrimary = Color(0xFF16132B);
  static const textSecondary = Color(0xFF5F5E72);
  static const textHint = Color(0xFF9392A3);
  static const divider = Color(0xFFEBE4D8);

  static const bgDark = Color(0xFF0D1A10);
  static const bgCardDark = Color(0xFF142617);
  static const bgSectionDark = Color(0xFF1C3320);
  static const textPrimaryDark = Color(0xFFF4F7F4);
  static const textSecondaryDark = Color(0xFFA6B5A8);
  static const dividerDark = Color(0xFF253C29);

  // ---- Category accents ----
  static const catFood = Color(0xFFE8715A);
  static const catGrocery = Color(0xFF1B5E20);
  static const catPharmacy = Color(0xFFEAB308);
  static const catThrift = Color(0xFFEC4899);
  static const catTailoring = Color(0xFF7C5DFA);
  static const catElectronics = Color(0xFF2563EB);
  static const catGifts = Color(0xFFDB2777);

  // ---- Role identity colors ----
  static const roleCustomer = Color(0xFFE91E63);
  static const roleCustomerAccent = Color(0xFFF06292);
  static const roleCustomerSoft = Color(0xFFFFB199);

  static const roleVendor = Color(0xFFFF7A00);
  static const roleVendorAccent = Color(0xFFFFB347);
  static const roleVendorSoft = Color(0xFFFFE0B2);

  static const roleRider = Color(0xFF7B2FF7);
  static const roleRiderAccent = Color(0xFF5C6CFF);
  static const roleRiderSoft = Color(0xFFD9C6FF);

  static const roleAdmin = Color(0xFF2563EB);

  static final List<Color> gradientPrimary = [primary, primaryLight];
  static final List<Color> gradientDark = [primaryDark, primary];
  static final List<Color> gradientSuccess = [success, const Color(0xFF059669)];
  static final List<Color> gradientAccent = [accent, accentLight];

  static final List<Color> customerGradient = [
    roleCustomer,
    roleCustomerAccent,
    roleCustomerSoft,
  ];
  static final List<Color> vendorGradient = [
    roleVendor,
    roleVendorAccent,
    roleVendorSoft,
  ];
  static final List<Color> riderGradient = [
    roleRider,
    roleRiderAccent,
    roleRiderSoft,
  ];

  static const headerText = Color(0xFFFFFFFF);
  static final Color headerGlass = Colors.white.withValues(alpha: 0.14);
  static final Color headerShape = Colors.white.withValues(alpha: 0.06);
}

/// Consistent spacing scale.
class AppSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 28.0;
  static const xxxl = 40.0;
}

/// Consistent corner-radius scale.
class AppRadius {
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 26.0;
  static const pill = 999.0;
}

/// Soft, consistent elevation shadows.
class AppShadow {
  static List<BoxShadow> soft = [
    BoxShadow(
      color: AppColors.primaryDark.withValues(alpha: 0.045),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];
  static List<BoxShadow> card = [
    BoxShadow(
      color: AppColors.primaryDark.withValues(alpha: 0.055),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];
  static List<BoxShadow> floating = [
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.22),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
}

class AppTextStyles {
  static TextStyle displayLarge(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        height: 1.15,
        color: AppColors.textPrimary,
      );

  static TextStyle displayMedium(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.2,
        color: AppColors.textPrimary,
      );

  static TextStyle headlineLarge(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: AppColors.textPrimary,
      );

  static TextStyle headlineMedium(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      );

  static TextStyle titleLarge(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      );

  static TextStyle titleMedium(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      );

  static TextStyle bodyLarge(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: AppColors.textPrimary,
      );

  static TextStyle bodyMedium(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: AppColors.textSecondary,
      );

  static TextStyle bodySmall(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 11.5,
        fontWeight: FontWeight.w400,
        color: AppColors.textHint,
      );

  static TextStyle labelLarge(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      );

  static TextStyle caption(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 10.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: AppColors.textHint,
      );

  static TextStyle price(BuildContext ctx) => GoogleFonts.poppins(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: AppColors.accent,
        letterSpacing: -0.2,
      );
}

class AppTheme {
  static TextStyle? _withUrduFallback(TextStyle? style) => style?.copyWith(
        fontFamilyFallback: const ['Noto Naskh Arabic', 'Noto Nastaliq Urdu'],
      );

  static TextTheme _urduTextTheme(TextTheme theme) => TextTheme(
        displayLarge: _withUrduFallback(theme.displayLarge),
        displayMedium: _withUrduFallback(theme.displayMedium),
        displaySmall: _withUrduFallback(theme.displaySmall),
        headlineLarge: _withUrduFallback(theme.headlineLarge),
        headlineMedium: _withUrduFallback(theme.headlineMedium),
        headlineSmall: _withUrduFallback(theme.headlineSmall),
        titleLarge: _withUrduFallback(theme.titleLarge),
        titleMedium: _withUrduFallback(theme.titleMedium),
        titleSmall: _withUrduFallback(theme.titleSmall),
        bodyLarge: _withUrduFallback(theme.bodyLarge),
        bodyMedium: _withUrduFallback(theme.bodyMedium),
        bodySmall: _withUrduFallback(theme.bodySmall),
        labelLarge: _withUrduFallback(theme.labelLarge),
        labelMedium: _withUrduFallback(theme.labelMedium),
        labelSmall: _withUrduFallback(theme.labelSmall),
      );

  static ThemeData get lightUrdu =>
      light.copyWith(textTheme: _urduTextTheme(light.textTheme));

  static ThemeData get darkUrdu =>
      dark.copyWith(textTheme: _urduTextTheme(dark.textTheme));

  static ThemeData get light {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bgLight,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        surface: AppColors.bgCard,
        error: AppColors.error,
        brightness: Brightness.light,
      ),
      textTheme: GoogleFonts.poppinsTextTheme(base.textTheme).apply(
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.bgLight,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: const BorderSide(color: AppColors.cardBorder),
        ),
        shadowColor: AppColors.primaryDark.withValues(alpha: 0.05),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        hintStyle: GoogleFonts.poppins(color: AppColors.textHint, fontSize: 13.5),
        labelStyle: GoogleFonts.poppins(
          color: AppColors.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary, width: 1.4),
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textHint,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          elevation: WidgetStateProperty.all(6),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: GoogleFonts.poppins(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 0,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.primary,
        labelStyle: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          side: const BorderSide(color: AppColors.cardBorder),
        ),
        side: const BorderSide(color: AppColors.cardBorder),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.primaryDark,
        contentTextStyle: GoogleFonts.poppins(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
      ),
    );
  }

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bgDark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primaryLight,
        secondary: AppColors.accent,
        surface: AppColors.bgCardDark,
        error: AppColors.error,
        brightness: Brightness.dark,
      ),
      textTheme: GoogleFonts.poppinsTextTheme(base.textTheme).apply(
        bodyColor: AppColors.textPrimaryDark,
        displayColor: AppColors.textPrimaryDark,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.bgDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        iconTheme: const IconThemeData(color: AppColors.textPrimaryDark),
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimaryDark,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgCardDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.bgSectionDark,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.xl,
          vertical: AppSpace.lg,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(
            color: AppColors.primaryLight,
            width: 1.5,
          ),
        ),
        hintStyle: GoogleFonts.poppins(
          color: AppColors.textSecondaryDark,
          fontSize: 14,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryLight,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.dividerDark,
        thickness: 1,
        space: 0,
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.bgCardDark,
        selectedItemColor: AppColors.primaryLight,
        unselectedItemColor: AppColors.textSecondaryDark,
        type: BottomNavigationBarType.fixed,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.bgCardDark,
        titleTextStyle: GoogleFonts.poppins(
          color: AppColors.textPrimaryDark,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: GoogleFonts.poppins(
          color: AppColors.textSecondaryDark,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
      ),
    );
  }
}
