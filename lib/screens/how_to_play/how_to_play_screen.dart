import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/widgets/animated_bird_widget.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Visual guide explaining Sky Rush controls, obstacles, scoring, and records.
class HowToPlayScreen extends StatelessWidget {
  const HowToPlayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Column(
              children: [
                Row(
                  children: [
                    CustomButton(
                      width: 50,
                      height: 46,
                      borderRadius: 15,
                      padding: EdgeInsets.zero,
                      icon: Icons.arrow_back_rounded,
                      color: AppColors.cardCream,
                      shadowColor: const Color(0xFFCBB68E),
                      textColor: AppColors.textDark,
                      onPressed: () => Get.back(),
                    ),
                    const Expanded(
                      child: Center(
                        child: Text(
                          'HOW TO PLAY',
                          style: AppTextStyles.headingWhite,
                        ),
                      ),
                    ),
                    const SizedBox(width: 50),
                  ],
                ),

                const SizedBox(height: 14),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 58),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        children: [
                          // Interactive animated mini preview
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF33B8FF), Color(0xFF83DCFF)],
                              ),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: AppColors.inkOutline,
                                width: 3,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x361B2440),
                                  offset: Offset(0, 6),
                                  blurRadius: 0,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const AnimatedBirdWidget(
                                  size: 74,
                                  bobAmplitude: 7,
                                ),
                                const SizedBox(width: 16),
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.sunnyYellow,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: AppColors.inkOutline,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: const Text(
                                          'TAP ANYWHERE',
                                          style: TextStyle(
                                            fontFamily: AppTextStyles.fontFamily,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.inkOutline,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        'Keep tapping smoothly to glide through every sky gap!',
                                        style: TextStyle(
                                          fontFamily: AppTextStyles.fontFamily,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),

                          const _GuideStepCard(
                            step: 1,
                            icon: Icons.touch_app_rounded,
                            color: AppColors.skyBlue,
                            title: 'Tap to Fly',
                            description:
                                'Tap anywhere on the screen to flap upward. Gravity pulls you down between taps.',
                          ),
                          const SizedBox(height: 12),
                          const _GuideStepCard(
                            step: 2,
                            icon: Icons.shield_rounded,
                            color: AppColors.coralRed,
                            title: 'Avoid Obstacles',
                            description:
                                'Steer clear of the emerald sky pillars, the ground below, and the top sky boundary.',
                          ),
                          const SizedBox(height: 12),
                          const _GuideStepCard(
                            step: 3,
                            icon: Icons.compare_arrows_rounded,
                            color: AppColors.mintGreen,
                            title: 'Pass Through Gaps',
                            description:
                                'Aim cleanly for the open space between upper and lower pillars. Speed increases as you progress!',
                          ),
                          const SizedBox(height: 12),
                          const _GuideStepCard(
                            step: 4,
                            icon: Icons.monetization_on_rounded,
                            color: AppColors.goldenOrange,
                            title: 'Collect Coins & Earn Points',
                            description:
                                'Clear pillar gaps for +1 point and grab spinning gold coins to unlock 10 unique bird skins!',
                          ),
                          const SizedBox(height: 12),
                          const _GuideStepCard(
                            step: 5,
                            icon: Icons.emoji_events_rounded,
                            color: AppColors.purpleAccent,
                            title: 'Beat Your High Score',
                            description:
                                'Set new personal records and unlock Bronze (10+), Silver (25+), Gold (50+), and Platinum (100+) medals!',
                          ),

                          const SizedBox(height: 20),

                          CustomButton(
                            width: double.infinity,
                            height: 60,
                            fontSize: 21,
                            label: 'START FLYING',
                            icon: Icons.play_arrow_rounded,
                            color: AppColors.mintGreen,
                            shadowColor: AppColors.emeraldDark,
                            onPressed: () => Get.offNamed(AppRoutes.gameplay),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuideStepCard extends StatelessWidget {
  const _GuideStepCard({
    required this.step,
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
  });

  final int step;
  final IconData icon;
  final Color color;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.cardCream,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.inkOutline, width: 2.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E1B2440),
            offset: Offset(0, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.inkOutline, width: 2),
            ),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$step. $title',
                  style: AppTextStyles.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: AppTextStyles.body.copyWith(fontSize: 13.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
