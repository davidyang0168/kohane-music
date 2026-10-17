import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

/// 组装亮 / 暗 [ThemeData]。
class AppTheme {
  AppTheme._();

  static ThemeData get light => _build(AppColors.light, Brightness.light);

  static ThemeData get dark => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors colors, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: colors.brand,
      brightness: brightness,
      primary: colors.brand,
      surface: colors.cardBg,
      onSurface: colors.primaryText,
      error: colors.danger,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.scaffoldBg,
      canvasColor: Colors.transparent,
      dividerColor: colors.divider,
      extensions: [colors],
      appBarTheme: AppBarTheme(
        backgroundColor: colors.scaffoldBg,
        foregroundColor: colors.primaryText,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: colors.cardBg,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.cardBg,
        titleTextStyle: TextStyle(
          color: colors.primaryText,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        contentTextStyle: TextStyle(color: colors.secondaryText, fontSize: 14),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      textTheme: TextTheme(
        bodyLarge: TextStyle(color: colors.primaryText),
        bodyMedium: TextStyle(color: colors.primaryText),
        bodySmall: TextStyle(color: colors.secondaryText),
        titleLarge: TextStyle(
          color: colors.primaryText,
          fontWeight: FontWeight.bold,
        ),
      ),
      iconTheme: IconThemeData(color: colors.primaryText),
      listTileTheme: ListTileThemeData(
        iconColor: colors.primaryText,
        textColor: colors.primaryText,
      ),
    );
  }
}
