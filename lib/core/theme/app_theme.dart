import 'package:flutter/material.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';

/// Material theme configured for Sky Rush UI consistency.
class AppTheme {
  AppTheme._();

  static ThemeData get themeData {
    return ThemeData(
      useMaterial3: true,
      fontFamily: AppTextStyles.fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.skyTop,
        primary: AppColors.skyTop,
        secondary: AppColors.sunnyYellow,
        surface: AppColors.cardCream,
      ),
      scaffoldBackgroundColor: AppColors.skyTop,
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.cardCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
        ),
      ),
    );
  }
}
