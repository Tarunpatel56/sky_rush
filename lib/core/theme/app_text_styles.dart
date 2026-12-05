import 'package:flutter/material.dart';
import 'package:sky_rush/core/theme/app_colors.dart';

/// Consistent typography definitions using the bundled Rubik font family.
class AppTextStyles {
  AppTextStyles._();

  static const String fontFamily = 'Rubik';

  static const TextStyle displayTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 48,
    fontWeight: FontWeight.w700,
    color: Colors.white,
    letterSpacing: 1.5,
    height: 1.05,
    shadows: [
      Shadow(color: AppColors.inkOutline, offset: Offset(0, 4), blurRadius: 0),
      Shadow(color: Color(0x44000000), offset: Offset(0, 8), blurRadius: 12),
    ],
  );

  static const TextStyle heading = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
    letterSpacing: 0.4,
  );

  static const TextStyle headingWhite = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    color: Colors.white,
    letterSpacing: 0.4,
    shadows: [
      Shadow(color: Color(0x551B2440), offset: Offset(0, 3), blurRadius: 4),
    ],
  );

  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: AppColors.textMuted,
    height: 1.4,
  );

  static const TextStyle buttonLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: Colors.white,
    letterSpacing: 0.8,
    shadows: [
      Shadow(color: Color(0x44000000), offset: Offset(0, 2), blurRadius: 2),
    ],
  );

  static const TextStyle hudScore = TextStyle(
    fontFamily: fontFamily,
    fontSize: 54,
    fontWeight: FontWeight.w700,
    color: Colors.white,
    shadows: [
      Shadow(color: AppColors.inkOutline, offset: Offset(0, 4), blurRadius: 0),
    ],
  );

  static const TextStyle statNumber = TextStyle(
    fontFamily: fontFamily,
    fontSize: 34,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );

  static const TextStyle statLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: AppColors.textMuted,
    letterSpacing: 1.1,
  );
}
