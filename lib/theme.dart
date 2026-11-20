import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const Color background = Color(0xFF121212);
  static const Color elevatedBackground = Color(0xFF282828);
  static const Color primaryAccent = Color(0xFF1DB954);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB3B3B3);
  static const Color bottomNavigationBar = Colors.black87; // approximation

  static ThemeData get darkTheme {
    return ThemeData.dark().copyWith(
      scaffoldBackgroundColor: background,
      primaryColor: primaryAccent,
      focusColor: Colors.transparent,
      highlightColor: Colors.transparent,
      splashColor: Colors.white10,
      colorScheme: const ColorScheme.dark(
        primary: primaryAccent,
        surface: elevatedBackground,
      ),
      textTheme: ThemeData.dark().textTheme.copyWith(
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
