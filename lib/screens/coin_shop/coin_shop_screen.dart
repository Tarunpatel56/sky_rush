import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/data/models/coin_package_data.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/widgets/banner_ad_widget.dart';
import 'package:sky_rush/widgets/coin_balance_pill.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Coin Shop powered by real Google Play Billing & voluntary Rewarded Ads.
class CoinShopScreen extends StatefulWidget {
  const CoinShopScreen({super.key});

  @override
  State<CoinShopScreen> createState() => _CoinShopScreenState();
}

class _CoinShopScreenState extends State<CoinShopScreen> {
  bool _watchingAd = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Get.isRegistered<IAPManager>()) {
        Get.find<IAPManager>().ensureProductsLoaded();
      }
    });
  }

  Future<void> _watchBonusAd() async {
    if (_watchingAd) return;
    final adMgr = Get.find<AdManager>();
    final coinMgr = Get.find<CoinManager>();

    setState(() => _watchingAd = true);
    final result = await adMgr.showRewardedAd(
      placement: 'coin_shop_bonus',
      enforceMenuCooldown: true,
      onRewardEarned: (rewardId) async {
        await coinMgr.grantRewardedAdCoins(
          amount: GameConfig.rewardedBonusCoins,
          rewardEventId: rewardId,
          placement: 'coin_shop',
        );
      },
    );
    if (!mounted) return;
    setState(() => _watchingAd = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.rewardGranted
              ? '+${GameConfig.rewardedBonusCoins} bonus coins added!'
              : (result.message ?? 'Ad did not complete. No coins granted.'),
        ),
        backgroundColor:
            result.rewardGranted ? AppColors.emeraldDark : AppColors.deepNavy,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final iap = Get.find<IAPManager>();

    return Scaffold(
      body: SkyBackdrop(
        child: Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Column(
                    children: [
                      // Header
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
                                  'COIN SHOP',
                                  style: AppTextStyles.headingWhite,
                                ),
                              ),
                            ),
                          ),
                          const CoinBalancePill(),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Store status / loading / pending / error / diagnostic banner
                      Obx(() {
                        final loadingProducts = iap.isLoadingProducts.value;
                        final msg = iap.lastStatusMessage.value;
                        final pending = iap.isPurchasePending.value;
                        final isErr = iap.lastPurchaseWasError.value;
                        if (!loadingProducts && !pending && msg.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        final displayText = loadingProducts
                            ? 'Connecting to Google Play Billing...'
                            : (msg.isNotEmpty
                                ? msg
                                : 'Processing Google Play transaction...');
                        final showSpinner = loadingProducts || pending;
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isErr && !loadingProducts
                                ? const Color(0xFFFFE5E7)
                                : const Color(0xFFE7F7FF),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isErr && !loadingProducts
                                  ? AppColors.coralRed
                                  : AppColors.royalBlue,
                              width: 2,
                            ),
                          ),
                          child: Row(
                            children: [
                              if (showSpinner)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              else
                                Icon(
                                  isErr
                                      ? Icons.info_outline_rounded
                                      : Icons.check_circle_outline_rounded,
                                  color: isErr
                                      ? AppColors.crimsonDark
                                      : AppColors.emeraldDark,
                                  size: 20,
                                ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  displayText,
                                  style: const TextStyle(
                                    fontFamily: AppTextStyles.fontFamily,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.only(bottom: 18),
                          children: [
                            // Free Rewarded Ad Bonus card
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFFD84D), Color(0xFFFF9F1C)],
                                ),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: AppColors.inkOutline,
                                  width: 3,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.ondemand_video_rounded,
                                    color: AppColors.inkOutline,
                                    size: 38,
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'FREE +50 COINS',
                                          style: AppTextStyles.titleMedium,
                                        ),
                                        Text(
                                          'Watch a short rewarded ad',
                                          style: TextStyle(
                                            fontFamily: AppTextStyles.fontFamily,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.inkOutline,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  CustomButton(
                                    height: 44,
                                    fontSize: 13.5,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    label: _watchingAd ? 'LOADING' : 'WATCH AD',
                                    color: AppColors.mintGreen,
                                    shadowColor: AppColors.emeraldDark,
                                    onPressed: _watchingAd ? () {} : _watchBonusAd,
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 12),

                            // Remove Ads non-consumable IAP card
                            Obx(() {
                              final state = iap.stateForProduct(
                                ShopCatalog.removeAdsProductId,
                                isConsumable: false,
                              );
                              final realPrice = iap.localizedPriceFor(
                                ShopCatalog.removeAdsProductId,
                              );
                              final errReason = iap.reasonForProduct(
                                ShopCatalog.removeAdsProductId,
                              );
                              final subtitle = switch (state) {
                                StoreProductUiState.purchased =>
                                  'Owned • Banners & interstitials disabled',
                                StoreProductUiState.loading =>
                                  'Loading Google Play price...',
                                StoreProductUiState.purchasing =>
                                  'Opening Google Play checkout...',
                                StoreProductUiState.pending =>
                                  'Payment pending Google Play confirmation',
                                StoreProductUiState.available =>
                                  'Disables banners & interstitials • ${realPrice ?? ''}',
                                StoreProductUiState.error =>
                                  errReason ?? 'Google Play error. Tap to retry.',
                                StoreProductUiState.unavailable =>
                                  errReason ??
                                  'Unavailable in Google Play (keeps optional rewarded ads)',
                              };

                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.cardCream,
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: AppColors.inkOutline,
                                    width: 3,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: AppColors.purpleAccent
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(
                                        Icons.block_rounded,
                                        color: AppColors.purpleAccent,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Remove Ads',
                                            style: AppTextStyles.titleMedium,
                                          ),
                                          Text(
                                            subtitle,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTextStyles.body
                                                .copyWith(fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _StoreActionButton(
                                      state: state,
                                      activeColor: AppColors.purpleAccent,
                                      activeShadow: AppColors.purpleDark,
                                      onPressed: () {
                                        if (state == StoreProductUiState.error) {
                                          iap.refreshStoreProducts();
                                        } else if (state ==
                                            StoreProductUiState.available) {
                                          iap.purchaseRemoveAds();
                                        } else if (state ==
                                            StoreProductUiState.unavailable) {
                                          iap.purchaseRemoveAds();
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              );
                            }),

                            const SizedBox(height: 14),

                            // Real-Money Coin Packs
                            Obx(() {
                              final loading = iap.isLoadingProducts.value &&
                                  iap.storeProducts.isEmpty;
                              if (loading) {
                                return Column(
                                  children: ShopCatalog.coinPackages.map((pkg) {
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: _CoinPackageRow(
                                        package: pkg,
                                        localizedPrice: null,
                                        state: StoreProductUiState.loading,
                                        justPurchased: false,
                                        reason: null,
                                        onAction: () {},
                                      ),
                                    );
                                  }).toList(),
                                );
                              }

                              return Column(
                                children: ShopCatalog.coinPackages.map((pkg) {
                                  final realPrice =
                                      iap.localizedPriceFor(pkg.productId);
                                  final state = iap.stateForProduct(
                                    pkg.productId,
                                    isConsumable: true,
                                  );
                                  final justPurchased =
                                      iap.lastPurchasedProductId.value ==
                                          pkg.productId;
                                  final reason =
                                      iap.reasonForProduct(pkg.productId);

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _CoinPackageRow(
                                      package: pkg,
                                      localizedPrice: realPrice,
                                      state: state,
                                      justPurchased: justPurchased,
                                      reason: reason,
                                      onAction: () {
                                        if (state ==
                                            StoreProductUiState.error) {
                                          iap.refreshStoreProducts();
                                        } else if (state ==
                                                StoreProductUiState.available ||
                                            state ==
                                                StoreProductUiState
                                                    .unavailable) {
                                          iap.purchaseCoinPackage(pkg);
                                        }
                                      },
                                    ),
                                  );
                                }).toList(),
                              );
                            }),

                            const SizedBox(height: 8),

                            // Restore & Refresh Play Store buttons
                            Row(
                              children: [
                                Expanded(
                                  child: CustomButton(
                                    height: 46,
                                    fontSize: 14,
                                    label: 'RESTORE PURCHASES',
                                    icon: Icons.restore_rounded,
                                    color: AppColors.skyBlue,
                                    shadowColor: AppColors.royalBlue,
                                    onPressed: () => iap.restorePurchases(),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                CustomButton(
                                  width: 52,
                                  height: 46,
                                  padding: EdgeInsets.zero,
                                  icon: Icons.refresh_rounded,
                                  color: AppColors.cardCream,
                                  shadowColor: const Color(0xFFCBB68E),
                                  textColor: AppColors.textDark,
                                  onPressed: () => iap.refreshStoreProducts(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SkyBannerAdWidget(placement: AdBannerPlacement.coinShop),
          ],
        ),
      ),
    );
  }
}

class _StoreActionButton extends StatelessWidget {
  const _StoreActionButton({
    required this.state,
    required this.activeColor,
    required this.activeShadow,
    required this.onPressed,
  });

  final StoreProductUiState state;
  final Color activeColor;
  final Color activeShadow;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (state == StoreProductUiState.purchased) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.mintGreen,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.inkOutline, width: 2),
        ),
        child: const Text(
          'PURCHASED',
          style: TextStyle(
            fontFamily: AppTextStyles.fontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      );
    }

    final (label, color, shadow, textColor) = switch (state) {
      StoreProductUiState.loading => (
          'LOADING',
          const Color(0xFF8CA0B8),
          const Color(0xFF607288),
          Colors.white,
        ),
      StoreProductUiState.available => (
          'PURCHASE',
          activeColor,
          activeShadow,
          Colors.white,
        ),
      StoreProductUiState.purchasing => (
          'PURCHASING',
          const Color(0xFF7B90A8),
          const Color(0xFF53667D),
          Colors.white,
        ),
      StoreProductUiState.pending => (
          'PENDING',
          AppColors.sunnyYellow,
          const Color(0xFFCC8200),
          AppColors.inkOutline,
        ),
      StoreProductUiState.unavailable => (
          'UNAVAILABLE',
          const Color(0xFF9AA8BA),
          const Color(0xFF6B7787),
          Colors.white,
        ),
      StoreProductUiState.error => (
          'ERROR',
          AppColors.coralRed,
          AppColors.crimsonDark,
          Colors.white,
        ),
      StoreProductUiState.purchased => (
          'PURCHASED',
          AppColors.mintGreen,
          AppColors.emeraldDark,
          Colors.white,
        ),
    };

    final interactive = state == StoreProductUiState.available ||
        state == StoreProductUiState.error ||
        state == StoreProductUiState.unavailable;

    return CustomButton(
      height: 44,
      fontSize: 12,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      label: label,
      color: color,
      shadowColor: shadow,
      textColor: textColor,
      onPressed: interactive ? onPressed : () {},
    );
  }
}

class _CoinPackageRow extends StatelessWidget {
  const _CoinPackageRow({
    required this.package,
    required this.localizedPrice,
    required this.state,
    required this.justPurchased,
    required this.reason,
    required this.onAction,
  });

  final CoinPackageData package;
  final String? localizedPrice;
  final StoreProductUiState state;
  final bool justPurchased;
  final String? reason;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final subtitle = switch (state) {
      StoreProductUiState.loading => 'Loading from Google Play...',
      StoreProductUiState.available =>
        '${package.title} • ${localizedPrice ?? ''}',
      StoreProductUiState.purchasing => 'Opening Google Play checkout...',
      StoreProductUiState.pending => 'Pending Google Play confirmation',
      StoreProductUiState.purchased =>
        'Purchased${localizedPrice != null ? ' ($localizedPrice)' : ''}',
      StoreProductUiState.error =>
        reason ?? 'Google Play error. Tap to retry.',
      StoreProductUiState.unavailable =>
        reason ?? 'Unavailable in Google Play',
    };

    return Container(
      padding: const EdgeInsets.all(14),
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
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: package.accentColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Image.asset(
                AssetPaths.coinFull,
                width: 34,
                height: 34,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.monetization_on_rounded,
                  color: AppColors.sunnyYellow,
                  size: 32,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${package.coins} Coins',
                      style: AppTextStyles.titleMedium,
                    ),
                    if (justPurchased)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.mintGreen,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'PURCHASED',
                          style: TextStyle(
                            fontFamily: AppTextStyles.fontFamily,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else if (package.badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: package.accentColor,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          package.badge!,
                          style: const TextStyle(
                            fontFamily: AppTextStyles.fontFamily,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _StoreActionButton(
            state: state,
            activeColor: AppColors.mintGreen,
            activeShadow: AppColors.emeraldDark,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}
