import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/widgets/custom_button.dart';

/// Modal overlay displayed while gameplay is paused.
class PauseOverlay extends StatelessWidget {
  const PauseOverlay({
    super.key,
    required this.onResume,
    required this.onRestart,
    required this.onHome,
  });

  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<SettingsController>();

    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.overlayBarrier,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.88, end: 1.0),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) {
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: AppColors.cardCream,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: AppColors.inkOutline,
                        width: 3.5,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x550D1E36),
                          offset: Offset(0, 12),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.skyBlue,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: AppColors.inkOutline,
                              width: 2.5,
                            ),
                          ),
                          child: const Text(
                            'PAUSED',
                            style: AppTextStyles.headingWhite,
                          ),
                        ),

                        const SizedBox(height: 18),

                        // Quick Sound & Music controls
                        Obx(
                          () => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF6ECCF),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: AppColors.cardWarmBorder,
                                width: 2,
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.volume_up_rounded,
                                      color: AppColors.emeraldDark,
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        'Sound Effects',
                                        style: AppTextStyles.titleMedium,
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: settings.soundEnabled.value,
                                      activeTrackColor: AppColors.mintGreen,
                                      activeThumbColor: Colors.white,
                                      onChanged: (v) => settings.toggleSound(v),
                                    ),
                                  ],
                                ),
                                const Divider(
                                  color: AppColors.cardWarmBorder,
                                  height: 8,
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.music_note_rounded,
                                      color: AppColors.royalBlue,
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        'Music',
                                        style: AppTextStyles.titleMedium,
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: settings.musicEnabled.value,
                                      activeTrackColor: AppColors.skyBlue,
                                      activeThumbColor: Colors.white,
                                      onChanged: (v) => settings.toggleMusic(v),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        CustomButton(
                          width: double.infinity,
                          height: 56,
                          label: 'RESUME',
                          icon: Icons.play_arrow_rounded,
                          color: AppColors.mintGreen,
                          shadowColor: AppColors.emeraldDark,
                          onPressed: onResume,
                        ),
                        const SizedBox(height: 12),
                        CustomButton(
                          width: double.infinity,
                          height: 52,
                          fontSize: 18,
                          label: 'RESTART',
                          icon: Icons.refresh_rounded,
                          color: AppColors.goldenOrange,
                          shadowColor: const Color(0xFFC85D00),
                          onPressed: onRestart,
                        ),
                        const SizedBox(height: 12),
                        CustomButton(
                          width: double.infinity,
                          height: 52,
                          fontSize: 18,
                          label: 'HOME',
                          icon: Icons.home_rounded,
                          color: AppColors.skyBlue,
                          shadowColor: AppColors.royalBlue,
                          onPressed: onHome,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
