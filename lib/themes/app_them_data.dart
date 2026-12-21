import 'package:flutter/material.dart';

class AppThemeData {
  static const Color primary50 = Color(0xFFE8F7EC);
  static const Color primary100 = Color(0xFFBFE8CB);
  static const Color primary200 = Color(0xFF7FD69A);
  static Color primary300 = const Color(0xFF39B85A);
  static const Color primary400 = Color(0xFF278640);
  static const Color primary500 = Color(0xFF145226);
  static const Color primary600 = Color(0xFF062E13);

  static const Color surface = Color(0xFFF9FAFB);
  static const Color surfaceDark = Color(0xFF030712);

  static const Color info50 = Color(0xFFE5F9FF);
  static const Color info100 = Color(0xFFACECFF);
  static const Color info200 = Color(0xFF72DEFF);
  static const Color info300 = Color(0xFF38D0FF);
  static const Color info400 = Color(0xFF2692B2);
  static const Color info500 = Color(0xFF135366);
  static const Color info600 = Color(0xFF00141A);

  static const Color danger50 = Color(0xFFFFE5E6);
  static const Color danger100 = Color(0xFFFFACAE);
  static const Color danger200 = Color(0xFFFF7277);
  static const Color danger300 = Color(0xFFFF3840);
  static const Color danger400 = Color(0xFFB2262B);
  static const Color danger500 = Color(0xFF661316);
  static const Color danger600 = Color(0xFF1A0001);

  static const Color secondary50 = Color(0xFFEBE5FF);
  static const Color secondary100 = Color(0xFFC0ABFF);
  static const Color secondary200 = Color(0xFF9472FF);
  static const Color secondary300 = Color(0xFF6839FF);
  static const Color secondary400 = Color(0xFF4826B2);
  static const Color secondary500 = Color(0xFF271366);
  static const Color secondary600 = Color(0xFF06001A);

  static const Color success50 = Color(0xFFE5FFF5);
  static const Color success100 = Color(0xFFA1FFD9);
  static const Color success200 = Color(0xFF5DFFBE);
  static const Color success300 = Color(0xFF19FFA3);
  static const Color success400 = Color(0xFF10B271);
  static const Color success500 = Color(0xFF086640);
  static const Color success600 = Color(0xFF001A0F);

  static const Color lightGreen = Color(0XFFEFF9EB);
  static const Color darkGreen = Color(0XFF3F8826);

  static const Color warning50 = Color(0xFFFFF8E5);
  static const Color warning100 = Color(0xFFFFE9AB);
  static const Color warning200 = Color(0xFFFFDA72);
  static const Color warning300 = Color(0xFFFFCB39);
  static const Color warning400 = Color(0xFFB28D26);
  static const Color warning500 = Color(0xFF665013);
  static const Color warning600 = Color(0xFF191200);

  static const Color grey50 = Color(0xFFFFFFFF);
  static const Color grey100 = Color(0xFFF3F4F6);
  static const Color grey200 = Color(0xFFE5E7EB);
  static const Color grey300 = Color(0xFFD1D5DB);
  static const Color grey400 = Color(0xFF9CA3AF);
  static const Color grey500 = Color(0xFF6B7280);
  static const Color grey600 = Color(0xFF4B5563);
  static const Color grey700 = Color(0xFF374151);
  static const Color grey800 = Color(0xFF1F2937);
  static const Color grey900 = Color(0xFF111827);

  static const Color outrageous300 = Color(0xFFFF6839);

  static const String black = 'Urbanist-Black';
  static const String bold = 'Urbanist-Bold';
  static const String extraBold = 'Urbanist-ExtraBold';
  static const String extraLight = 'Urbanist-ExtraLight';
  static const String light = 'Urbanist-Light';
  static const String medium = 'Urbanist-Medium';
  static const String regular = 'Urbanist-Regular';
  static const String semiBold = 'Urbanist-SemiBold';
  static const String thin = 'Urbanist-Thin';

  // ─────────────────────────────────────────────────────────────
  //  Design tokens — vibrant redesign (2026)
  //  Additive layer: gradients, shadows, radii & spacing so the UI
  //  can feel modern & appetizing without touching the palette.
  // ─────────────────────────────────────────────────────────────

  /// Shifts a colour's HSL lightness — used to derive gradient shades from
  /// the runtime brand colour so admin "dynamic colour" changes propagate.
  static Color shiftLightness(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness + amount).clamp(0.0, 1.0))
        .toColor();
  }

  /// Brand gradient shades — DERIVED from [primary300], which is assigned at
  /// runtime from the admin panel (`app_customer_color`). Getters, not
  /// constants, so they always reflect the current dynamic colour.
  static Color get primaryGradientStart =>
      shiftLightness(primary300, 0.06);

  static Color get primaryGradientEnd =>
      shiftLightness(primary300, -0.05);

  static LinearGradient get primaryGradient => LinearGradient(
    colors: [primaryGradientStart, primaryGradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Softer tint gradient for large surfaces (splash, headers, hero cards).
  static LinearGradient get brandGradientSoft => LinearGradient(
    colors: [
      shiftLightness(primary300, 0.09),
      shiftLightness(primary300, -0.02),
    ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// Subtle scrim used on top of food imagery for legible text.
  static const LinearGradient imageScrim = LinearGradient(
    colors: [Colors.transparent, Color(0xCC000000)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  // Corner radii scale.
  static const double radiusSm = 10;
  static const double radiusMd = 16;
  static const double radiusLg = 22;
  static const double radiusXl = 28;
  static const double radiusPill = 100;

  // Spacing scale (4-pt based).
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;

  /// Soft ambient shadow for cards on light surfaces.
  static List<BoxShadow> cardShadow = [
    BoxShadow(
      color: grey900.withOpacity(0.06),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ];

  /// Coloured glow beneath primary CTAs. Getter so it follows the runtime
  /// dynamic brand colour instead of caching the compile-time default.
  static List<BoxShadow> get primaryGlow => [
    BoxShadow(
      color: primary300.withOpacity(0.35),
      blurRadius: 16,
      offset: const Offset(0, 8),
    ),
  ];

  /// Elevated shadow for floating elements (bottom nav, FABs).
  static List<BoxShadow> floatShadow = [
    BoxShadow(
      color: grey900.withOpacity(0.10),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];
}