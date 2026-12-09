import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// KOMA Design Tokens
///
/// Synthesis of:
/// 1. German Bauhaus & Dieter Rams: 8pt grid, 1px hairlines, 2px crisp radii,
///    single functional accent (Braun Signal Orange).
/// 2. Japanese Zen (Ma / 間): Generous whitespace, Sumi ink & Washi paper neutrals.
/// 3. Western Classical Typography: Editorial serif headings paired with
///    geometric sans UI and tabular monospace technical metrics.
class KomaColors {
  const KomaColors._();

  // Braun / Rams functional signal accent — strictly for playhead & active state
  static const Color signalOrange = Color(0xFFD9531E);
  static const Color signalOrangeLight = Color(0xFFC84716);

  // Sumi Dark (Cinema default)
  static const Color sumiBg = Color(0xFF0E0E0D);
  static const Color sumiSurface = Color(0xFF161614);
  static const Color sumiElevated = Color(0xFF1F1F1C);
  static const Color sumiHairline = Color(0xFF2B2A26);
  static const Color sumiInkPrimary = Color(0xFFECE9E2);
  static const Color sumiInkSecondary = Color(0xFF9B978E);
  static const Color sumiInkMuted = Color(0xFF636058);

  // Washi Light (Daytime editorial library)
  static const Color washiBg = Color(0xFFF4F1EA);
  static const Color washiSurface = Color(0xFFECE8DF);
  static const Color washiElevated = Color(0xFFE3DED3);
  static const Color washiHairline = Color(0xFFD3CEC2);
  static const Color washiInkPrimary = Color(0xFF181715);
  static const Color washiInkSecondary = Color(0xFF5C5952);
  static const Color washiInkMuted = Color(0xFF8C887E);
}

class KomaTheme {
  const KomaTheme._();

  static const double radiusSharp = 2.0;
  static const double hairlineWidth = 1.0;

  static TextStyle serifDisplay(BuildContext context, {double size = 28}) {
    final color = Theme.of(context).colorScheme.onSurface;
    return GoogleFonts.cormorantGaramond(
      fontSize: size,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.4,
      height: 1.15,
      color: color,
    );
  }

  static TextStyle monoMetric(
    BuildContext context, {
    double size = 12,
    Color? color,
    FontWeight weight = FontWeight.w400,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: 0.6,
      color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      surface: KomaColors.sumiBg,
      surfaceContainerLow: KomaColors.sumiSurface,
      surfaceContainer: KomaColors.sumiElevated,
      primary: KomaColors.signalOrange,
      onPrimary: Color(0xFFFFFFFF),
      onSurface: KomaColors.sumiInkPrimary,
      onSurfaceVariant: KomaColors.sumiInkSecondary,
      outline: KomaColors.sumiHairline,
      outlineVariant: KomaColors.sumiHairline,
    );
    return _buildTheme(scheme, KomaColors.sumiBg, KomaColors.sumiHairline);
  }

  static ThemeData light() {
    const scheme = ColorScheme.light(
      surface: KomaColors.washiBg,
      surfaceContainerLow: KomaColors.washiSurface,
      surfaceContainer: KomaColors.washiElevated,
      primary: KomaColors.signalOrangeLight,
      onPrimary: Color(0xFFFFFFFF),
      onSurface: KomaColors.washiInkPrimary,
      onSurfaceVariant: KomaColors.washiInkSecondary,
      outline: KomaColors.washiHairline,
      outlineVariant: KomaColors.washiHairline,
    );
    return _buildTheme(scheme, KomaColors.washiBg, KomaColors.washiHairline);
  }

  static ThemeData _buildTheme(
    ColorScheme scheme,
    Color scaffoldBg,
    Color hairline,
  ) {
    final baseText = GoogleFonts.interTextTheme(
      scheme.brightness == Brightness.dark
          ? ThemeData.dark().textTheme
          : ThemeData.light().textTheme,
    ).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      textTheme: baseText,
      dividerTheme: DividerThemeData(
        color: hairline,
        thickness: hairlineWidth,
        space: hairlineWidth,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSharp),
          side: BorderSide(color: hairline, width: hairlineWidth),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSharp),
          borderSide: BorderSide(color: hairline, width: hairlineWidth),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSharp),
          borderSide: BorderSide(color: hairline, width: hairlineWidth),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSharp),
          borderSide: BorderSide(color: scheme.primary, width: 1.2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSharp),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: hairline, width: hairlineWidth),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSharp),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
    );
  }
}
