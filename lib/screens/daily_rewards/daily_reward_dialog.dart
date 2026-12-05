import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/game/managers/daily_reward_manager.dart';
import 'package:sky_rush/widgets/custom_button.dart';

/// 7-day escalating Daily Login Reward modal with countdown & claim animation.
class DailyRewardDialog extends StatefulWidget {
  const DailyRewardDialog({super.key});

  @override
  State<DailyRewardDialog> createState() => _DailyRewardDialogState();
}

class _DailyRewardDialogState extends State<DailyRewardDialog> {
  int? _justClaimedAmount;

  @override
  void initState() {
    super.initState();
    Get.find<DailyRewardManager>().startCountdownTicker();
  }

  @override
  void dispose() {
    if (Get.isRegistered<DailyRewardManager>()) {
      Get.find<DailyRewardManager>().stopCountdownTicker();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final daily = Get.find<DailyRewardManager>();

    return Dialog(
      backgroundColor: AppColors.cardCream,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: AppColors.inkOutline, width: 3.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Obx(() {
            final currentDayIdx = daily.currentDayIndex.value;
            final canClaim = daily.canClaimToday.value;
            final countdown = daily.countdownFormatted.value;

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.sunnyYellow, AppColors.goldenOrange],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.inkOutline,
                      width: 2.5,
                    ),
                  ),
                  child: const Text(
                    'DAILY REWARDS',
                    style: AppTextStyles.heading,
                  ),
                ),

                const SizedBox(height: 12),

                if (_justClaimedAmount != null)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.7, end: 1.0),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.elasticOut,
                    builder: (context, s, child) =>
                        Transform.scale(scale: s, child: child),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.mintGreen.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.emeraldDark,
                          width: 2,
                        ),
                      ),
                      child: Text(
                        'Claimed +$_justClaimedAmount Coins!',
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.emeraldDark,
                        ),
                      ),
                    ),
                  ),

                // 7-day grid
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: List.generate(
                    DailyRewardManager.dailyCoinRewards.length,
                    (i) {
                      final reward = DailyRewardManager.dailyCoinRewards[i];
                      final isToday = i == currentDayIdx;
                      final isCompleted = i < currentDayIdx;
                      final isDay7 = i == 6;

                      return Container(
                        width: isDay7 ? 176 : 84,
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isToday && canClaim
                              ? const Color(0xFFFFF1BA)
                              : (isCompleted
                                  ? const Color(0xFFDFF7E8)
                                  : Colors.white),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isToday
                                ? AppColors.goldenOrange
                                : AppColors.inkOutline,
                            width: isToday ? 3 : 2,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'DAY ${i + 1}',
                              style: const TextStyle(
                                fontFamily: AppTextStyles.fontFamily,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (isCompleted)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.emeraldDark,
                                size: 24,
                              )
                            else
                              Image.asset(
                                AssetPaths.coinFull,
                                width: 24,
                                height: 24,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.monetization_on_rounded,
                                  color: AppColors.sunnyYellow,
                                  size: 24,
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              '+$reward',
                              style: const TextStyle(
                                fontFamily: AppTextStyles.fontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 16),

                if (!canClaim)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3E7C8),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Next reward in $countdown',
                      style: AppTextStyles.titleMedium.copyWith(fontSize: 15),
                    ),
                  )
                else
                  CustomButton(
                    width: double.infinity,
                    height: 54,
                    label: 'CLAIM +${daily.nextRewardCoins} COINS',
                    icon: Icons.card_giftcard_rounded,
                    color: AppColors.mintGreen,
                    shadowColor: AppColors.emeraldDark,
                    onPressed: () async {
                      final amount = await daily.claimTodayReward();
                      if (amount > 0 && mounted) {
                        setState(() => _justClaimedAmount = amount);
                      }
                    },
                  ),

                const SizedBox(height: 10),

                if (daily.claimHistory.isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Recent: ${daily.claimHistory.last}',
                      style: AppTextStyles.body.copyWith(fontSize: 11.5),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],

                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('CLOSE'),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
