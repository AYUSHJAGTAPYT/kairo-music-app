import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const Color background = Color(0xFF121212);
  static const Color surfaceRaised = Color(0xFF1E1E1E);
  static const Color surfaceCard = Color(0xFF242424);
  static const Color elevatedBackground = Color(0xFF282828);
  static const Color primaryAccent = Color(0xFF1DB954);
  static const Color vividGreen = Color(0xFF1ED760);
  static const Color danger = Color(0xFFE91429);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB3B3B3);
  static const Color subtleBorder = Color(0x14FFFFFF);
  static const Color bottomNavigationBar = Color(0xF0000000);

  static String sanitizeDisplayName(String? raw, {String fallback = 'Kairo User'}) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return fallback;
    if (trimmed.toLowerCase().contains('spotify')) {
      return trimmed
          .replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
          .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo')
          .trim();
    }
    return trimmed;
  }

  static String safeInitial(String? name, {String? existingInitial}) {
    if (existingInitial != null && existingInitial.trim().isNotEmpty && existingInitial.trim().toUpperCase() != 'S') {
      return String.fromCharCode(existingInitial.trim().runes.first).toUpperCase();
    }
    final clean = sanitizeDisplayName(name);
    if (clean.isEmpty) return 'K';
    final first = String.fromCharCode(clean.runes.first).toUpperCase();
    return first == 'S' ? 'K' : first;
  }

  static ThemeData get darkTheme {
    final base = ThemeData.dark();
    return base.copyWith(
      scaffoldBackgroundColor: background,
      primaryColor: primaryAccent,
      focusColor: Colors.transparent,
      highlightColor: Colors.white.withValues(alpha: 0.06),
      splashColor: Colors.white.withValues(alpha: 0.08),
      splashFactory: InkRipple.splashFactory,
      colorScheme: const ColorScheme.dark(
        primary: vividGreen,
        secondary: primaryAccent,
        surface: elevatedBackground,
        error: danger,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF282828),
        contentTextStyle: const TextStyle(
          fontFamily: 'Montserrat',
          color: textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 130),
        elevation: 6,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textTheme: base.textTheme.apply(fontFamily: 'Montserrat').copyWith(
        titleLarge: const TextStyle(
          fontFamily: 'Montserrat',
          color: textPrimary,
          fontWeight: FontWeight.bold,
        ),
        titleMedium: const TextStyle(
          fontFamily: 'Montserrat',
          color: textPrimary,
          fontWeight: FontWeight.bold,
        ),
        titleSmall: const TextStyle(
          fontFamily: 'Montserrat',
          color: textPrimary,
          fontWeight: FontWeight.bold,
        ),
        bodyLarge: const TextStyle(
          fontFamily: 'Montserrat',
          color: textPrimary,
        ),
        bodyMedium: const TextStyle(
          fontFamily: 'Montserrat',
          color: textPrimary,
        ),
        labelLarge: const TextStyle(
          fontFamily: 'Montserrat',
          color: textSecondary,
          fontWeight: FontWeight.w500,
        ),
        labelMedium: const TextStyle(
          fontFamily: 'Montserrat',
          color: textSecondary,
          fontWeight: FontWeight.w500,
        ),
        labelSmall: const TextStyle(
          fontFamily: 'Montserrat',
          color: textSecondary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
