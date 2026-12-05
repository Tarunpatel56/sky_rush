import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';

/// Compact cartoon wallet badge displaying live player coin balance.
class CoinBalancePill extends StatelessWidget {
  const CoinBalancePill({
    super.key,
    this.onTap,
  });

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final coinCtrl = Get.isRegistered<CoinManager>()
        ? Get.find<CoinManager>()
        : null;

    Widget buildPill(int balance) {
      return InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.cardCream,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.inkOutline, width: 2.3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x361B2440),
                offset: Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                AssetPaths.coinFull,
                width: 22,
                height: 22,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.monetization_on_rounded,
                  color: AppColors.sunnyYellow,
                  size: 22,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$balance',
                style: const TextStyle(
                  fontFamily: AppTextStyles.fontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(
                  Icons.add_circle_rounded,
                  color: AppColors.emeraldDark,
                  size: 18,
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (coinCtrl == null) {
      return buildPill(0);
    }

    return Obx(() => buildPill(coinCtrl.walletBalance.value));
  }
}
