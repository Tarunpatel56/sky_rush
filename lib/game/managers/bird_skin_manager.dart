import 'package:get/get.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/transaction_manager.dart';

enum SkinPurchaseStatus {
  purchased,
  insufficientCoins,
  alreadyUnlocked,
  invalid,
}

class SkinPurchaseOutcome {
  const SkinPurchaseOutcome({
    required this.status,
    required this.skin,
    required this.remainingCoins,
  });

  final SkinPurchaseStatus status;
  final BirdSkinData skin;
  final int remainingCoins;
}

/// Manages all 10 unlockable Sky Rush bird skins, purchases, and equipping.
class BirdSkinManager extends GetxController {
  BirdSkinManager({
    required StorageService storageService,
    required TransactionManager transactionManager,
    required CoinManager coinManager,
    required AudioManager audioManager,
    required AnalyticsManager analyticsManager,
  })  : _storage = storageService,
        _tx = transactionManager,
        _coins = coinManager,
        _audio = audioManager,
        _analytics = analyticsManager;

  final StorageService _storage;
  final TransactionManager _tx;
  final CoinManager _coins;
  final AudioManager _audio;
  final AnalyticsManager _analytics;

  final RxSet<String> unlockedSkinIds = <String>{BirdSkinCatalog.defaultSkinId}.obs;
  final RxString selectedSkinId = BirdSkinCatalog.defaultSkinId.obs;

  List<BirdSkinData> get skins => BirdSkinCatalog.allSkins;

  BirdSkinData get selectedSkin => BirdSkinCatalog.byId(selectedSkinId.value);

  bool isUnlocked(String skinId) => unlockedSkinIds.contains(skinId);

  bool isSelected(String skinId) => selectedSkinId.value == skinId;

  int get nonDefaultUnlockedCount => unlockedSkinIds
      .where((id) => id != BirdSkinCatalog.defaultSkinId)
      .length;

  Future<void> initialize() async {
    await _storage.init();
    unlockedSkinIds
      ..clear()
      ..addAll(_tx.unlockedSkins);

    final savedSelected = _storage.getSelectedSkinId();
    if (unlockedSkinIds.contains(savedSelected)) {
      selectedSkinId.value = savedSelected;
    } else {
      selectedSkinId.value = BirdSkinCatalog.defaultSkinId;
      await _storage.setSelectedSkinId(BirdSkinCatalog.defaultSkinId);
    }
  }

  /// Purchases [skinId] using coins if affordable, unlocks permanently, and equips it.
  Future<SkinPurchaseOutcome> purchaseSkin(String skinId) async {
    final skin = BirdSkinCatalog.byId(skinId);
    if (skin.id != skinId) {
      return SkinPurchaseOutcome(
        status: SkinPurchaseStatus.invalid,
        skin: skin,
        remainingCoins: _coins.walletBalance.value,
      );
    }

    if (isUnlocked(skinId)) {
      return SkinPurchaseOutcome(
        status: SkinPurchaseStatus.alreadyUnlocked,
        skin: skin,
        remainingCoins: _coins.walletBalance.value,
      );
    }

    if (_coins.walletBalance.value < skin.price) {
      return SkinPurchaseOutcome(
        status: SkinPurchaseStatus.insufficientCoins,
        skin: skin,
        remainingCoins: _coins.walletBalance.value,
      );
    }

    final txResult = await _tx.purchaseSkin(
      skinId: skin.id,
      price: skin.price,
    );

    if (!txResult.success) {
      return SkinPurchaseOutcome(
        status: txResult.wasDuplicate
            ? SkinPurchaseStatus.alreadyUnlocked
            : SkinPurchaseStatus.insufficientCoins,
        skin: skin,
        remainingCoins: _coins.walletBalance.value,
      );
    }

    unlockedSkinIds.add(skin.id);
    _coins.syncBalance();
    await equipSkin(skin.id, playSound: false);
    await _audio.playPurchase();
    await _analytics.logSkinPurchase(skinId: skin.id, price: skin.price);

    return SkinPurchaseOutcome(
      status: SkinPurchaseStatus.purchased,
      skin: skin,
      remainingCoins: _coins.walletBalance.value,
    );
  }

  /// Equips an owned skin permanently.
  Future<bool> equipSkin(String skinId, {bool playSound = true}) async {
    if (!isUnlocked(skinId)) return false;
    selectedSkinId.value = skinId;
    await _storage.setSelectedSkinId(skinId);
    await _analytics.logBirdSelected(skinId: skinId);
    if (playSound) {
      await _audio.playClick();
    }
    return true;
  }

  /// Unequips a custom skin back to the default Classic Bird.
  Future<void> unequipToClassic() async {
    await equipSkin(BirdSkinCatalog.defaultSkinId);
  }
}
