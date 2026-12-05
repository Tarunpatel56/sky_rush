import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/services/ad_service.dart';
import 'package:sky_rush/widgets/animated_bird_widget.dart';
import 'package:sky_rush/widgets/banner_ad_widget.dart';
import 'package:sky_rush/widgets/coin_balance_pill.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Bird Customization Shop displaying 20 distinct birds with rarity filters,
/// live animated preview, purchase confirmation, insufficient balance handling,
/// and equip/unequip controls.
class BirdShopScreen extends StatefulWidget {
  const BirdShopScreen({super.key});

  @override
  State<BirdShopScreen> createState() => _BirdShopScreenState();
}

class _BirdShopScreenState extends State<BirdShopScreen> {
  late String _previewSkinId;
  SkinRarity? _selectedRarityFilter;

  String _formatCoins(int coins) {
    final s = coins.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return buf.toString();
  }

  @override
  void initState() {
    super.initState();
    final skinMgr = Get.find<BirdSkinManager>();
    _previewSkinId = skinMgr.selectedSkinId.value;
  }

  @override
  Widget build(BuildContext context) {
    final skinMgr = Get.find<BirdSkinManager>();
    final coinMgr = Get.find<CoinManager>();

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
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'BIRD SHOP',
                                    style: AppTextStyles.headingWhite,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          CoinBalancePill(
                            onTap: () => Get.toNamed(AppRoutes.coinShop),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Live Preview Hero Card
                      Obx(() {
                        final preview = BirdSkinCatalog.byId(_previewSkinId);
                        final unlocked = skinMgr.isUnlocked(preview.id);
                        final equipped = skinMgr.isSelected(preview.id);
                        final wallet = coinMgr.walletBalance.value;

                        return _PreviewHeroCard(
                          skin: preview,
                          formattedPrice: _formatCoins(preview.price),
                          isUnlocked: unlocked,
                          isEquipped: equipped,
                          canAfford: wallet >= preview.price,
                          onBuy: () => _confirmPurchase(context, preview),
                          onEquip: () => skinMgr.equipSkin(preview.id),
                          onUnequip: () => skinMgr.unequipToClassic(),
                        );
                      }),

                      const SizedBox(height: 10),

                      // Rarity filter bar for 20 birds (all chips visible at once)
                      Row(
                        children: [
                          Expanded(
                            child: _RarityFilterChip(
                              label: 'ALL (${skinMgr.skins.length})',
                              active: _selectedRarityFilter == null,
                              color: AppColors.royalBlue,
                              onTap: () =>
                                  setState(() => _selectedRarityFilter = null),
                            ),
                          ),
                          for (final rarity in SkinRarity.values) ...[
                            const SizedBox(width: 6),
                            Expanded(
                              child: _RarityFilterChip(
                                label: rarity.label,
                                active: _selectedRarityFilter == rarity,
                                color: rarity.color,
                                onTap: () => setState(
                                    () => _selectedRarityFilter = rarity),
                              ),
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 10),

                      // Grid of 20 Bird Skins
                      Expanded(
                        child: Obx(() {
                          final unlockedSet = skinMgr.unlockedSkinIds;
                          final equippedId = skinMgr.selectedSkinId.value;
                          final visibleSkins = _selectedRarityFilter == null
                              ? skinMgr.skins
                              : skinMgr.skins
                                  .where(
                                    (s) => s.rarity == _selectedRarityFilter,
                                  )
                                  .toList(growable: false);

                          return GridView.builder(
                            padding: const EdgeInsets.only(bottom: 18),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 190,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 0.90,
                            ),
                            itemCount: visibleSkins.length,
                            itemBuilder: (context, index) {
                              final skin = visibleSkins[index];
                              final unlocked = unlockedSet.contains(skin.id);
                              final equipped = equippedId == skin.id;
                              final selectedForPreview =
                                  _previewSkinId == skin.id;

                              return RepaintBoundary(
                                child: _SkinTile(
                                  skin: skin,
                                  formattedPrice: _formatCoins(skin.price),
                                  unlocked: unlocked,
                                  equipped: equipped,
                                  selectedForPreview: selectedForPreview,
                                  onTap: () {
                                    if (Get.isRegistered<SettingsController>()) {
                                      Get.find<SettingsController>()
                                          .playButtonFeedback();
                                    }
                                    setState(() => _previewSkinId = skin.id);
                                  },
                                ),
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
            const SkyBannerAdWidget(placement: AdBannerPlacement.birdShop),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmPurchase(
    BuildContext context,
    BirdSkinData skin,
  ) async {
    final coinMgr = Get.find<CoinManager>();
    final skinMgr = Get.find<BirdSkinManager>();

    if (coinMgr.walletBalance.value < skin.price) {
      await _showInsufficientCoinsDialog(context, skin);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.inkOutline, width: 3),
        ),
        title: Text('Unlock ${skin.name}?', style: AppTextStyles.heading),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBirdWidget(size: 86, bobAmplitude: 6, skin: skin),
            const SizedBox(height: 10),
            Text(
              skin.tagline,
              textAlign: TextAlign.center,
              style: AppTextStyles.body,
            ),
            const SizedBox(height: 12),
            Text(
              'Price: ${_formatCoins(skin.price)} Coins',
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.goldenOrange,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          CustomButton(
            label: 'BUY NOW',
            height: 44,
            fontSize: 16,
            color: AppColors.mintGreen,
            shadowColor: AppColors.emeraldDark,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final outcome = await skinMgr.purchaseSkin(skin.id);
    if (!mounted) return;

    if (outcome.status == SkinPurchaseStatus.purchased) {
      if (Get.isRegistered<MissionManager>()) {
        await Get.find<MissionManager>()
            .recordBirdUnlocked(skinMgr.nonDefaultUnlockedCount);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${skin.name} unlocked and equipped!'),
          backgroundColor: AppColors.emeraldDark,
        ),
      );
    } else if (outcome.status == SkinPurchaseStatus.insufficientCoins) {
      if (!context.mounted) return;
      await _showInsufficientCoinsDialog(context, skin);
    }
  }

  Future<void> _showInsufficientCoinsDialog(
    BuildContext context,
    BirdSkinData skin,
  ) async {
    final coinMgr = Get.find<CoinManager>();
    final missing = skin.price - coinMgr.walletBalance.value;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.inkOutline, width: 3),
        ),
        title: const Text('Not Enough Coins', style: AppTextStyles.heading),
        content: Text(
          'You need ${_formatCoins(missing)} more coins to unlock ${skin.name}.\n\n'
          'Collect coins in flight, complete missions & achievements, watch a bonus ad, or visit the Coin Shop!',
          style: AppTextStyles.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CLOSE'),
          ),
          CustomButton(
            label: 'COIN SHOP',
            height: 44,
            fontSize: 15,
            color: AppColors.goldenOrange,
            shadowColor: const Color(0xFFC85D00),
            onPressed: () {
              Navigator.of(ctx).pop();
              Get.toNamed(AppRoutes.coinShop);
            },
          ),
        ],
      ),
    );
  }
}

class _RarityFilterChip extends StatelessWidget {
  const _RarityFilterChip({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: active ? color : AppColors.cardCream,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.inkOutline, width: 2),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTextStyles.fontFamily,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppColors.textDark,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewHeroCard extends StatelessWidget {
  const _PreviewHeroCard({
    required this.skin,
    required this.formattedPrice,
    required this.isUnlocked,
    required this.isEquipped,
    required this.canAfford,
    required this.onBuy,
    required this.onEquip,
    required this.onUnequip,
  });

  final BirdSkinData skin;
  final String formattedPrice;
  final bool isUnlocked;
  final bool isEquipped;
  final bool canAfford;
  final VoidCallback onBuy;
  final VoidCallback onEquip;
  final VoidCallback onUnequip;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardCream,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.inkOutline, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x361B2440),
            offset: Offset(0, 7),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 82,
            height: 78,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  skin.accentColor.withValues(alpha: 0.25),
                  skin.secondaryColor.withValues(alpha: 0.25),
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.cardWarmBorder, width: 2),
            ),
            child: Center(
              child: AnimatedBirdWidget(size: 66, bobAmplitude: 4, skin: skin),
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
                      skin.name,
                      style: AppTextStyles.titleMedium,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: skin.rarity.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        skin.rarity.label,
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontFamily,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: skin.rarity.color,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isUnlocked
                            ? AppColors.mintGreen.withValues(alpha: 0.22)
                            : AppColors.goldenOrange.withValues(alpha: 0.20),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isEquipped
                            ? 'EQUIPPED'
                            : (isUnlocked ? 'OWNED' : 'LOCKED'),
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontFamily,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isUnlocked
                              ? AppColors.emeraldDark
                              : const Color(0xFFB35400),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  skin.tagline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                if (!isUnlocked)
                  CustomButton(
                    width: double.infinity,
                    height: 40,
                    fontSize: 13.5,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    label: 'BUY • $formattedPrice COINS',
                    icon: Icons.lock_open_rounded,
                    color: canAfford
                        ? AppColors.mintGreen
                        : AppColors.goldenOrange,
                    shadowColor: canAfford
                        ? AppColors.emeraldDark
                        : const Color(0xFFC85D00),
                    onPressed: onBuy,
                  )
                else if (!isEquipped)
                  CustomButton(
                    width: double.infinity,
                    height: 40,
                    fontSize: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    label: 'EQUIP BIRD',
                    icon: Icons.check_circle_rounded,
                    color: AppColors.skyBlue,
                    shadowColor: AppColors.royalBlue,
                    onPressed: onEquip,
                  )
                else if (skin.id != BirdSkinCatalog.defaultSkinId)
                  CustomButton(
                    width: double.infinity,
                    height: 40,
                    fontSize: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    label: 'UNEQUIP',
                    icon: Icons.undo_rounded,
                    color: const Color(0xFFB4C0CF),
                    shadowColor: const Color(0xFF7D8B9D),
                    textColor: AppColors.textDark,
                    onPressed: onUnequip,
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldDark.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'ACTIVE IN FLIGHT',
                      style: TextStyle(
                        fontFamily: AppTextStyles.fontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emeraldDark,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkinTile extends StatelessWidget {
  const _SkinTile({
    required this.skin,
    required this.formattedPrice,
    required this.unlocked,
    required this.equipped,
    required this.selectedForPreview,
    required this.onTap,
  });

  final BirdSkinData skin;
  final String formattedPrice;
  final bool unlocked;
  final bool equipped;
  final bool selectedForPreview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selectedForPreview
              ? const Color(0xFFFFF3C4)
              : AppColors.cardCream,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selectedForPreview
                ? AppColors.goldenOrange
                : AppColors.inkOutline,
            width: selectedForPreview ? 3.5 : 2.5,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x281B2440),
              offset: Offset(0, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  skin.rarity.label,
                  style: TextStyle(
                    fontFamily: AppTextStyles.fontFamily,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: skin.rarity.color,
                  ),
                ),
                Icon(
                  equipped
                      ? Icons.check_circle_rounded
                      : (unlocked ? Icons.verified_rounded : Icons.lock_rounded),
                  size: 18,
                  color: equipped
                      ? AppColors.emeraldDark
                      : (unlocked ? AppColors.skyBlue : AppColors.textMuted),
                ),
              ],
            ),
            Expanded(
              child: Opacity(
                opacity: unlocked ? 1.0 : 0.88,
                child: Image.asset(
                  skin.fullUp,
                  cacheWidth: 140,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.flutter_dash_rounded,
                    size: 48,
                    color: skin.accentColor,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              skin.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontFamily,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: equipped
                    ? AppColors.mintGreen
                    : (unlocked
                        ? const Color(0xFFD6EEFF)
                        : const Color(0xFFF3E4BA)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!unlocked) ...[
                      Image.asset(
                        AssetPaths.coinFull,
                        width: 14,
                        height: 14,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.monetization_on_rounded,
                          size: 14,
                          color: AppColors.goldenOrange,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      equipped
                          ? 'EQUIPPED'
                          : (unlocked
                              ? 'OWNED'
                              : (skin.isFree ? 'FREE' : formattedPrice)),
                      style: const TextStyle(
                        fontFamily: AppTextStyles.fontFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
