import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const primary = Color(0xFF2F6BFF);
  static const primaryDark = Color(0xFF1A4FD8);
  static const violet = Color(0xFF7C5CFF);
  static const teal = Color(0xFF14B8A6);
  static const primarySoft = Color(0xFFE8EEFF);
  static const ink = Color(0xFF101935);
  static const muted = Color(0xFF66708F);
  static const border = Color(0xFFE3E8F4);
  static const background = Color(0xFFF1F4FD);
  static const card = Colors.white;

  /// Translucent white used by glass surfaces.
  static const glass = Color(0xA6FFFFFF); // 65 %
  static const glassStrong = Color(0xD9FFFFFF); // 85 %
  static const glassBorder = Color(0xCCFFFFFF);

  static const taken = Color(0xFF16A34A);
  static const takenSoft = Color(0xFFE3F7EA);
  static const pending = Color(0xFFE59400);
  static const pendingSoft = Color(0xFFFFF3D6);
  static const missed = Color(0xFFE5484D);
  static const missedSoft = Color(0xFFFDE9EA);
  static const emergency = Color(0xFFE0332B);
  static const emergencyDark = Color(0xFFB3261E);

  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2F6BFF), Color(0xFF7C5CFF)],
  );

  static const sosGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF5A52), Color(0xFFD62B4F)],
  );

  /// Soft colour pairs for medicine icons, picked by name.
  static const medTints = [
    (Color(0xFF2F6BFF), Color(0xFFE6EDFF)),
    (Color(0xFF7C5CFF), Color(0xFFEFEAFF)),
    (Color(0xFFF97316), Color(0xFFFFEEE2)),
    (Color(0xFF0EA58C), Color(0xFFDDF6F0)),
    (Color(0xFFE5487D), Color(0xFFFDE6EF)),
  ];

  static (Color, Color) tintFor(String key) {
    var h = 0;
    for (final c in key.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return medTints[h % medTints.length];
  }
}

/// Soft gradient "mesh" painted behind every screen so the translucent
/// glass cards have something to show through.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEFF3FF), Color(0xFFF5F3FF), Color(0xFFEFF7F8)],
        ),
      ),
      child: Stack(
        children: [
          const _Blob(alignment: Alignment(-1.4, -1.1), color: Color(0x552F6BFF), size: 420),
          const _Blob(alignment: Alignment(1.5, -0.35), color: Color(0x407C5CFF), size: 380),
          const _Blob(alignment: Alignment(-1.2, 1.2), color: Color(0x3314B8A6), size: 420),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.alignment, required this.color, required this.size});
  final Alignment alignment;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Align(
          alignment: alignment,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Every pushed page gets the gradient backdrop, so scaffolds can stay
/// transparent and page transitions never show the page underneath.
class _BackdropTransitionsBuilder extends PageTransitionsBuilder {
  const _BackdropTransitionsBuilder();
  static const _inner = FadeForwardsPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      _inner.buildTransitions(route, context, animation, secondaryAnimation, AppBackdrop(child: child));
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      secondary: AppColors.violet,
      surface: Colors.white,
      error: AppColors.missed,
    ),
    scaffoldBackgroundColor: Colors.transparent,
  );
  final text = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
    bodyColor: AppColors.ink,
    displayColor: AppColors.ink,
  );
  final radius = BorderRadius.circular(18);
  return base.copyWith(
    textTheme: text,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _BackdropTransitionsBuilder(),
        TargetPlatform.iOS: _BackdropTransitionsBuilder(),
        TargetPlatform.windows: _BackdropTransitionsBuilder(),
        TargetPlatform.macOS: _BackdropTransitionsBuilder(),
        TargetPlatform.linux: _BackdropTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      foregroundColor: AppColors.ink,
      titleTextStyle: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: AppColors.ink, fontSize: 24),
    ),
    cardTheme: CardThemeData(
      color: AppColors.glass,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.glassBorder, width: 1.2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.glass,
        minimumSize: const Size.fromHeight(56),
        side: const BorderSide(color: AppColors.glassBorder, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: AppColors.glass,
        selectedBackgroundColor: AppColors.primary,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: AppColors.glassBorder),
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AppColors.glass,
      side: const BorderSide(color: AppColors.glassBorder),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.glassStrong,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.glassBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.glassBorder)),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
      prefixIconColor: AppColors.primary,
      labelStyle: const TextStyle(color: AppColors.muted),
      hintStyle: const TextStyle(color: Color(0xFFA3AABD)),
    ),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.primary),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Color(0xF7FFFFFF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
