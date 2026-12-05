import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/data/models/mission_data.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/widgets/coin_balance_pill.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Missions & Achievements screen tracking persistent gameplay & economy goals.
class MissionsScreen extends StatelessWidget {
  const MissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final missionMgr = Get.find<MissionManager>();

    return Scaffold(
      body: SkyBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    CustomButton(
                      width: 48,
                      height: 44,
                      borderRadius: 14,
                      padding: EdgeInsets.zero,
                      icon: Icons.arrow_back_rounded,
                      color: AppColors.cardCream,
                      shadowColor: const Color(0xFFCBB68E),
                      textColor: AppColors.textDark,
                      onPressed: () => Get.back(),
                    ),
                    const Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'MISSIONS',
                            style: AppTextStyles.headingWhite,
                          ),
                        ),
                      ),
                    ),
                    const CoinBalancePill(),
                  ],
                ),

                const SizedBox(height: 14),

                Expanded(
                  child: Obx(() {
                    final list = missionMgr.items;
                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 58),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = list[index];
                        return _MissionCard(
                          item: item,
                          onClaim: () async {
                            final reward = await missionMgr
                                .claimMissionReward(item.definition.id);
                            if (reward > 0 && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Mission completed! +$reward coins earned!',
                                  ),
                                  backgroundColor: AppColors.emeraldDark,
                                ),
                              );
                            }
                          },
                        );
                      },
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MissionCard extends StatelessWidget {
  const _MissionCard({
    required this.item,
    required this.onClaim,
  });

  final MissionStateItem item;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final def = item.definition;

    return Container(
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
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: def.isAchievement
                            ? AppColors.goldenOrange.withValues(alpha: 0.18)
                            : AppColors.skyBlue.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        def.isAchievement ? 'ACHIEVEMENT' : 'MISSION',
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontFamily,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: def.isAchievement
                              ? const Color(0xFFB35400)
                              : AppColors.royalBlue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        def.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  def.description,
                  style: AppTextStyles.body.copyWith(fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: item.ratio,
                    minHeight: 10,
                    backgroundColor: const Color(0xFFE7DAB8),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      item.isCompleted
                          ? AppColors.mintGreen
                          : AppColors.skyBlue,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.clampedProgress} / ${def.target}',
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontFamily,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    AssetPaths.coinFull,
                    width: 16,
                    height: 16,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.monetization_on_rounded,
                      size: 16,
                      color: AppColors.sunnyYellow,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '+${def.rewardCoins}',
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldenOrange,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (item.claimed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDFF7E8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'CLAIMED ✓',
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.emeraldDark,
                    ),
                  ),
                )
              else if (item.isClaimable)
                CustomButton(
                  height: 40,
                  fontSize: 13.5,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  label: 'CLAIM',
                  color: AppColors.mintGreen,
                  shadowColor: AppColors.emeraldDark,
                  onPressed: onClaim,
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEBE2CC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'ACTIVE',
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
