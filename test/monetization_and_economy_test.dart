import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';
import 'package:sky_rush/data/models/coin_package_data.dart';
import 'package:sky_rush/game/components/coin.dart';
import 'package:sky_rush/game/components/obstacle.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/coin_spawner.dart';
import 'package:sky_rush/game/managers/collision_manager.dart';
import 'package:sky_rush/game/managers/daily_reward_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/transaction_manager.dart';

class _NoopAudioHandle implements AudioPlayerHandle {
  int pauseCalls = 0;
  int resumeCalls = 0;

  @override
  Future<void> dispose() async {}
  @override
  Future<void> pause() async => pauseCalls++;
  @override
  Future<void> playAsset(String assetPath) async {}
  @override
  Future<void> resume() async => resumeCalls++;
  @override
  Future<void> setPlayerMode(dynamic mode) async {}
  @override
  Future<void> setReleaseMode(dynamic mode) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> stop() async {}
}

class _FakeAdBackend implements AdBackend {
  int sdkInitCalls = 0;
  bool failRewardedLoad = false;
  bool failInterstitialLoad = false;
  AdShowResult nextRewardedResult = const AdShowResult(
    shown: true,
    rewardGranted: true,
    rewardEventId: 'rew_1',
  );
  int interstitialShownCount = 0;

  @override
  Future<void> initializeSdk() async {
    sdkInitCalls++;
  }

  @override
  Future<bool> loadRewardedAd(String adUnitId) async => !failRewardedLoad;

  @override
  Future<AdShowResult> showRewardedAd() async => nextRewardedResult;

  @override
  Future<bool> loadInterstitialAd(String adUnitId) async =>
      !failInterstitialLoad;

  @override
  Future<bool> showInterstitialAd() async {
    interstitialShownCount++;
    return true;
  }

  @override
  void disposeInterstitial() {}

  @override
  void dispose() {}
}

class _FakeIapBackend extends IapBackend {
  bool available = true;
  String? unavailableReason;
  String? queryError;
  Set<String> notFoundIds = {};
  Map<String, String> customPrices = {};
  final StreamController<List<StorePurchaseUpdate>> controller =
      StreamController<List<StorePurchaseUpdate>>.broadcast();
  final List<String> completedPurchaseIds = [];
  int restoreCalls = 0;

  @override
  Stream<List<StorePurchaseUpdate>> get purchaseStream => controller.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<BillingAvailabilityResult> checkAvailability() async {
    return BillingAvailabilityResult(
      available: available,
      reason: available
          ? null
          : (unavailableReason ??
              'Google Play Billing unavailable in test environment.'),
    );
  }

  @override
  Future<StoreQueryOutput> queryProducts(Set<String> productIds) async {
    if (!available) {
      return const StoreQueryOutput(
        products: [],
        notFoundIds: [],
        errorMessage: 'Store unavailable',
      );
    }
    if (queryError != null) {
      return StoreQueryOutput(
        products: const [],
        notFoundIds: productIds.toList(),
        errorMessage: queryError,
        errorCode: 'billing_error',
      );
    }
    final products = <StoreProductItem>[];
    for (final pkg in ShopCatalog.coinPackages) {
      if (!notFoundIds.contains(pkg.productId)) {
        products.add(
          StoreProductItem(
            id: pkg.productId,
            title: pkg.title,
            description: '${pkg.coins} coins',
            price: customPrices[pkg.productId] ?? pkg.suggestedConsolePrice,
          ),
        );
      }
    }
    if (!notFoundIds.contains(ShopCatalog.removeAdsProductId)) {
      products.add(
        StoreProductItem(
          id: ShopCatalog.removeAdsProductId,
          title: 'Remove Ads',
          description: 'Remove banners and interstitials',
          price: customPrices[ShopCatalog.removeAdsProductId] ??
              ShopCatalog.removeAdsSuggestedConsolePrice,
        ),
      );
    }
    return StoreQueryOutput(
      products: products,
      notFoundIds: notFoundIds.toList(),
    );
  }

  @override
  Future<bool> buyConsumable(StoreProductItem product) async => available;

  @override
  Future<bool> buyNonConsumable(StoreProductItem product) async => available;

  @override
  Future<void> completePurchase(StorePurchaseUpdate purchase) async {
    completedPurchaseIds.add(purchase.purchaseId);
  }

  @override
  Future<void> restorePurchases() async {
    restoreCalls++;
  }

  @override
  void dispose() {
    controller.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Transaction ledger, coins, and skin economy', () {
    test('separates buckets, prevents duplicate rewards and negative balances', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      final tx = TransactionManager(storageService: storage);
      await tx.load();

      // Gameplay + Rewarded + Bonus + Paid buckets
      await tx.creditCoins(
        amount: 25,
        source: CoinSourceBucket.gameplay,
        transactionId: 'c1',
      );
      // Duplicate reward ID rejected
      final dup = await tx.creditCoins(
        amount: 25,
        source: CoinSourceBucket.gameplay,
        transactionId: 'c1',
      );
      expect(dup.success, isFalse);
      expect(dup.wasDuplicate, isTrue);

      await tx.creditCoins(
        amount: 50,
        source: CoinSourceBucket.rewardedAd,
        transactionId: 'ad_1',
      );
      await tx.creditCoins(
        amount: 500,
        source: CoinSourceBucket.paid,
        transactionId: 'gpa.1234',
        isIapPurchase: true,
      );
      // Duplicate IAP ID rejected
      final dupIap = await tx.creditCoins(
        amount: 500,
        source: CoinSourceBucket.paid,
        transactionId: 'gpa.1234',
        isIapPurchase: true,
      );
      expect(dupIap.wasDuplicate, isTrue);
      expect(tx.walletBalance, equals(575));
      expect(tx.gameplayCoins, equals(25));
      expect(tx.rewardedAdCoins, equals(50));
      expect(tx.paidCoins, equals(500));

      // Attempt unaffordable skin fails without negative balance
      final tooExpensive = await tx.purchaseSkin(skinId: 'shadow', price: 5000);
      expect(tooExpensive.success, isFalse);
      expect(tx.walletBalance, equals(575));

      // Affordable skin succeeds and persists across new TransactionManager instance
      final buyRed = await tx.purchaseSkin(skinId: 'red', price: 300);
      expect(buyRed.success, isTrue);
      expect(tx.walletBalance, equals(275));

      final txReloaded = TransactionManager(storageService: StorageService());
      await txReloaded.load();
      expect(txReloaded.walletBalance, equals(275));
      expect(txReloaded.unlockedSkins.contains('red'), isTrue);
    });

    test('CoinManager counts gameplay coins cleanly across app relaunches and legacy gp_* history', () async {
      // Seed legacy persisted `gp_1_1`..`gp_1_3` entries from an older install
      SharedPreferences.setMockInitialValues({
        AppConstants.keyEconomyLedger: jsonEncode({
          'gameplayCoins': 10,
          'rewardedAdCoins': 0,
          'paidCoins': 0,
          'bonusCoins': 0,
          'spentCoins': 0,
          'recentRewardTxIds': ['gp_1_1', 'gp_1_2', 'gp_1_3', 'daily_1'],
          'processedIapIds': <String>[],
        }),
      });

      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();
      expect(coins.walletBalance.value, equals(10));

      // First run after relaunch must count every coin cleanly without gp_* collision
      coins.startNewRun();
      expect(await coins.collectGameplayCoin(value: 1), isTrue);
      expect(await coins.collectGameplayCoin(value: 5), isTrue);
      expect(coins.runCoinsCollected.value, equals(6));
      expect(coins.walletBalance.value, equals(16));
      await coins.flushPendingCoins();

      // Persistent daily/reward dedup still preserved while gp_* is session-scoped
      final dailyDup = await tx.creditCoins(
        amount: 50,
        source: CoinSourceBucket.dailyOrMission,
        transactionId: 'daily_1',
      );
      expect(dailyDup.wasDuplicate, isTrue);

      // Simulate another app relaunch
      final tx2 = TransactionManager(storageService: StorageService());
      final coins2 = CoinManager(
        transactionManager: tx2,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins2.initialize();
      coins2.startNewRun();
      expect(await coins2.collectGameplayCoin(value: 1), isTrue);
      expect(coins2.runCoinsCollected.value, equals(1));
      expect(coins2.walletBalance.value, equals(17));
    });

    test('BirdSkinManager unlocks, equips, unequips, and persists across restart', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();
      await coins.grantBonusCoins(
        amount: 1600,
        transactionId: 'seed',
        sourceLabel: 'test',
      );

      final skins = BirdSkinManager(
        storageService: storage,
        transactionManager: tx,
        coinManager: coins,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await skins.initialize();

      expect(skins.skins.length, equals(20));
      expect(skins.selectedSkinId.value, equals('classic'));
      expect(BirdSkinCatalog.byId('phoenix').price, equals(100000));
      expect(BirdSkinCatalog.byId('galaxy').price, equals(15000));
      expect(BirdSkinCatalog.byId('lava').price, equals(60000));

      final insufficient = await skins.purchaseSkin('golden');
      expect(insufficient.status, equals(SkinPurchaseStatus.insufficientCoins));

      final buyBlue = await skins.purchaseSkin('blue');
      expect(buyBlue.status, equals(SkinPurchaseStatus.purchased));
      expect(skins.selectedSkinId.value, equals('blue'));
      expect(coins.walletBalance.value, equals(100));

      await skins.unequipToClassic();
      expect(skins.selectedSkinId.value, equals('classic'));

      await skins.equipSkin('blue');

      // Reload fresh session
      final tx2 = TransactionManager(storageService: storage);
      final coins2 = CoinManager(
        transactionManager: tx2,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins2.initialize();
      final skins2 = BirdSkinManager(
        storageService: storage,
        transactionManager: tx2,
        coinManager: coins2,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await skins2.initialize();
      expect(skins2.isUnlocked('blue'), isTrue);
      expect(skins2.selectedSkinId.value, equals('blue'));
    });

    test('CoinSpawner never places coins inside obstacle rectangles', () {
      final spawner = CoinSpawner();
      final obstacle = ObstaclePair(
        startX: 480,
        gapCenterY: 340,
        gapHeight: 160,
        onPassed: (_) {},
      );
      final spawned = <CoinComponent>[];

      for (var i = 0; i < 40; i++) {
        spawner.update(
          dt: 0.05,
          scrollSpeed: 200,
          worldWidth: 450,
          birdCenter: const Offset(120, 340),
          birdRadius: GameConfig.birdHitRadius,
          obstacles: [obstacle],
          onSpawn: spawned.add,
          onCollected: (_) {},
        );
      }

      for (final c in spawned) {
        final center = Offset(c.position.x, c.position.y);
        expect(
          CollisionManager.circleIntersectsRect(
            center,
            GameConfig.coinRadius,
            obstacle.topBodyRect,
          ),
          isFalse,
        );
        expect(
          CollisionManager.circleIntersectsRect(
            center,
            GameConfig.coinRadius,
            obstacle.bottomBodyRect,
          ),
          isFalse,
        );
      }
    });
  });

  group('Google AdMob rules & frequency caps', () {
    test('Rewarded ad grants only on completion, rejects cancellation/load-failure/duplicates', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 4, 12, 0, 0);
      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();

      final adBackend = _FakeAdBackend();
      final ads = AdManager(
        storageService: storage,
        analyticsManager: analytics,
        backend: adBackend,
        clock: () => now,
      );
      expect(AdConfig.useProductionIds, isFalse);
      expect(AdConfig.appId, equals(AdConfig.testAppId));
      expect(AdConfig.bannerAdUnitId, equals(AdConfig.testBannerUnitId));
      expect(AdConfig.interstitialAdUnitId, equals(AdConfig.testInterstitialUnitId));
      expect(AdConfig.rewardedAdUnitId, equals(AdConfig.testRewardedUnitId));
      expect(AdConfig.productionAppId, equals('ca-app-pub-9007636609574082~6324362938'));
      expect(AdConfig.productionBannerUnitId, equals('ca-app-pub-9007636609574082/6718068420'));
      expect(AdConfig.productionInterstitialUnitId, equals('ca-app-pub-9007636609574082/3217807113'));
      expect(AdConfig.productionRewardedUnitId, equals('ca-app-pub-9007636609574082/3506627907'));

      // Runtime manifest sync ensures -PADMOB_PROD=true switches all ad units
      AdConfig.setRuntimeManifestAppId(AdConfig.productionAppId);
      expect(AdConfig.useProductionIds, isTrue);
      expect(AdConfig.bannerAdUnitId, equals(AdConfig.productionBannerUnitId));
      expect(
        AdConfig.interstitialAdUnitId,
        equals(AdConfig.productionInterstitialUnitId),
      );
      expect(AdConfig.rewardedAdUnitId, equals(AdConfig.productionRewardedUnitId));
      AdConfig.setRuntimeManifestAppId(null);
      expect(AdConfig.useProductionIds, isFalse);

      await Future.wait([ads.initialize(), ads.initialize()]);
      expect(adBackend.sdkInitCalls, equals(1));

      // Active gameplay hard guard blocks rewarded & interstitial ads
      final duringPlay = await ads.showRewardedAd(
        placement: 'game',
        isGameplayActive: true,
        onRewardEarned: (id) => coins.grantRewardedAdCoins(rewardEventId: id),
      );
      expect(duringPlay.rewardGranted, isFalse);
      expect(
        await ads.maybeShowInterstitialAfterGameOver(
          totalGamesPlayed: 99,
          isGameplayActive: true,
        ),
        isFalse,
      );

      // Cancelled ad -> no reward
      adBackend.nextRewardedResult = const AdShowResult(
        shown: true,
        rewardGranted: false,
      );
      final cancelled = await ads.showRewardedAd(
        placement: 'menu',
        onRewardEarned: (id) => coins.grantRewardedAdCoins(rewardEventId: id),
      );
      expect(cancelled.rewardGranted, isFalse);
      expect(coins.walletBalance.value, equals(0));

      // Completed ad -> grants +50 coins once
      adBackend.nextRewardedResult = const AdShowResult(
        shown: true,
        rewardGranted: true,
        rewardEventId: 'ad_done_1',
      );
      final completed = await ads.showRewardedAd(
        placement: 'menu',
        enforceMenuCooldown: true,
        onRewardEarned: (id) => coins.grantRewardedAdCoins(rewardEventId: id),
      );
      expect(completed.rewardGranted, isTrue);
      expect(coins.walletBalance.value, equals(50));

      // Cooldown blocks immediate menu spam
      final cooled = await ads.showRewardedAd(
        placement: 'menu',
        enforceMenuCooldown: true,
        onRewardEarned: (id) => coins.grantRewardedAdCoins(rewardEventId: id),
      );
      expect(cooled.rewardGranted, isFalse);

      // Duplicate rewardEventId replay rejected even after cooldown expires
      now = now.add(const Duration(seconds: 60));
      adBackend.nextRewardedResult = const AdShowResult(
        shown: true,
        rewardGranted: true,
        rewardEventId: 'ad_done_1',
      );
      final replay = await ads.showRewardedAd(
        placement: 'menu',
        enforceMenuCooldown: true,
        onRewardEarned: (id) => coins.grantRewardedAdCoins(rewardEventId: id),
      );
      expect(replay.rewardGranted, isFalse);
      expect(coins.walletBalance.value, equals(50));

      // Load failure offline -> no reward, no crash
      now = now.add(const Duration(seconds: 60));
      adBackend.failRewardedLoad = true;
      await ads.preloadRewardedAd();
      final offline = await ads.showRewardedAd(
        placement: 'menu',
        onRewardEarned: (id) => coins.grantRewardedAdCoins(rewardEventId: id),
      );
      expect(offline.rewardGranted, isFalse);
      expect(coins.walletBalance.value, equals(50));
      ads.onClose();

      // Dynamic gameplay checker blocks all formats even when explicit flag omitted
      var playingNow = true;
      final guardedAds = AdManager(
        storageService: storage,
        analyticsManager: analytics,
        backend: _FakeAdBackend(),
        clock: () => now,
        isGameplayActiveChecker: () => playingNow,
      );
      await guardedAds.initialize();
      expect(guardedAds.canShowBannerFor(AdBannerPlacement.homeMenu), isFalse);
      final blockedReward = await guardedAds.showRewardedAd(
        placement: 'game',
        onRewardEarned: (id) => coins.grantRewardedAdCoins(rewardEventId: id),
      );
      expect(blockedReward.rewardGranted, isFalse);
      expect(
        await guardedAds.maybeShowInterstitialAfterGameOver(totalGamesPlayed: 9),
        isFalse,
      );
      playingNow = false;
      expect(guardedAds.canShowBannerFor(AdBannerPlacement.homeMenu), isTrue);
      guardedAds.onClose();
    });

    test('Interstitial enforces run & cooldown caps and stops after Remove Ads', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 4, 12, 0, 0);
      final storage = StorageService();
      final analytics = AnalyticsManager(storageService: storage);
      final backend = _FakeAdBackend();
      final ads = AdManager(
        storageService: storage,
        analyticsManager: analytics,
        backend: backend,
        clock: () => now,
      );
      await ads.initialize();

      // Runs 1 & 2 should NOT show interstitial
      expect(await ads.maybeShowInterstitialAfterGameOver(totalGamesPlayed: 1), isFalse);
      expect(await ads.maybeShowInterstitialAfterGameOver(totalGamesPlayed: 2), isFalse);

      // Run 3 triggers interstitial
      now = now.add(const Duration(minutes: 2));
      expect(await ads.maybeShowInterstitialAfterGameOver(totalGamesPlayed: 3), isTrue);
      expect(backend.interstitialShownCount, equals(1));

      // Remove Ads permanently disables interstitials
      await ads.setRemoveAdsOwned(true);
      expect(ads.canShowBannerFor(AdBannerPlacement.homeMenu), isFalse);
      now = now.add(const Duration(minutes: 10));
      for (var r = 4; r <= 10; r++) {
        expect(await ads.maybeShowInterstitialAfterGameOver(totalGamesPlayed: r), isFalse);
      }
      expect(backend.interstitialShownCount, equals(1));
      ads.onClose();
    });

    test('Repeated interstitial & rewarded sessions keep audio symmetric and skip active-gameplay preloads', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 5, 10, 0, 0);
      final bgmHandle = _NoopAudioHandle();
      var handleIdx = 0;
      final audio = AudioManager(
        handleFactory: () => handleIdx++ == 0 ? bgmHandle : _NoopAudioHandle(),
      );
      await audio.init(soundEnabled: true, musicEnabled: true);
      await audio.startMusic();

      final storage = StorageService();
      final analytics = AnalyticsManager(storageService: storage);
      final backend = _FakeAdBackend()
        ..nextRewardedResult = const AdShowResult(
          shown: true,
          rewardGranted: true,
          rewardEventId: 'rew_sym',
        );
      var playing = false;
      var readyOrPlaying = false;
      final ads = AdManager(
        storageService: storage,
        analyticsManager: analytics,
        audioManager: audio,
        backend: backend,
        clock: () => now,
        isGameplayActiveChecker: () => playing,
        isPreloadDeferredChecker: () => readyOrPlaying,
      );
      await ads.initialize();

      // Active gameplay or ready state must defer ad preloads (zero Run-2 WebView hitching)
      readyOrPlaying = true;
      expect(await ads.preloadRewardedAd(), isFalse);
      expect(await ads.preloadInterstitialAd(), isFalse);
      readyOrPlaying = false;

      playing = true;
      expect(await ads.preloadRewardedAd(), isFalse);
      expect(await ads.preloadInterstitialAd(), isFalse);
      playing = false;

      // Repeated 12-run interstitial cadence + repeated rewarded completions
      var shownCount = 0;
      for (var run = 1; run <= 12; run++) {
        now = now.add(const Duration(seconds: 100));
        if (await ads.maybeShowInterstitialAfterGameOver(totalGamesPlayed: run)) {
          shownCount++;
        }
      }
      expect(shownCount, equals(4));
      expect(backend.interstitialShownCount, equals(4));

      // Audio paused and resumed once per ad cleanly
      expect(bgmHandle.pauseCalls, equals(4));
      expect(bgmHandle.resumeCalls, equals(4));

      backend.nextRewardedResult = const AdShowResult(
        shown: true,
        rewardGranted: true,
        rewardEventId: 'rew_sym_2',
      );
      await ads.showRewardedAd(
        placement: 'game_over_revive',
        onRewardEarned: (_) async {
          playing = true; // Simulate immediate Revive back into flight!
        },
      );
      // Audio resumed & no extra pause leaked; pending preloads cancel cleanly
      expect(bgmHandle.pauseCalls, equals(5));
      expect(bgmHandle.resumeCalls, equals(5));
      ads.cancelPendingPreloads();

      ads.onClose();
      await audio.dispose();
    });
  });

  group('Google Play Billing & Remove Ads', () {
    test('handles verified coins, duplicate protection, pending, canceled, failed, and Remove Ads restore', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();
      final ads = AdManager(
        storageService: storage,
        analyticsManager: analytics,
        backend: _FakeAdBackend(),
      );
      await ads.initialize();

      final iapBackend = _FakeIapBackend();
      final iap = IAPManager(
        transactionManager: tx,
        coinManager: coins,
        adManager: ads,
        audioManager: audio,
        backend: iapBackend,
      );
      await iap.initialize();

      expect(iap.storeAvailable.value, isTrue);
      // Startup quiet restore runs once when Remove Ads is not owned
      expect(iapBackend.restoreCalls, equals(1));
      // All 6 products loaded with localized store prices
      expect(ShopCatalog.allProductIds.length, equals(6));
      for (final id in ShopCatalog.allProductIds) {
        expect(iap.isProductReady(id), isTrue);
        expect(iap.localizedPriceFor(id), isNotNull);
        expect(
          iap.stateForProduct(id, isConsumable: id != ShopCatalog.removeAdsProductId),
          equals(StoreProductUiState.available),
        );
      }
      expect(iap.localizedPriceFor('coins_500'), equals('₹29'));
      expect(iap.localizedPriceFor('coins_1200'), equals('₹59'));
      expect(iap.localizedPriceFor('coins_3000'), equals('₹129'));
      expect(iap.localizedPriceFor('coins_7000'), equals('₹249'));
      expect(iap.localizedPriceFor('coins_15000'), equals('₹499'));
      expect(iap.localizedPriceFor('remove_ads'), equals('₹99'));

      // Pending transaction must NOT grant coins and enters Pending UI state
      iapBackend.controller.add([
        const StorePurchaseUpdate(
          productId: 'coins_500',
          purchaseId: 'gpa.pending',
          status: PurchaseStatus.pending,
          verificationData: 'tok',
          pendingCompletePurchase: false,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(iap.isPurchasePending.value, isTrue);
      expect(
        iap.stateForProduct('coins_500', isConsumable: true),
        equals(StoreProductUiState.pending),
      );
      expect(coins.walletBalance.value, equals(0));

      // Cancelled & Error transactions must NOT grant coins and clear Pending
      iapBackend.controller.add([
        const StorePurchaseUpdate(
          productId: 'coins_500',
          purchaseId: 'gpa.cancel',
          status: PurchaseStatus.canceled,
          verificationData: '',
          pendingCompletePurchase: false,
        ),
        const StorePurchaseUpdate(
          productId: 'coins_500',
          purchaseId: 'gpa.err',
          status: PurchaseStatus.error,
          verificationData: '',
          pendingCompletePurchase: false,
          errorMessage: 'Card declined',
          errorCode: 'payment_declined',
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(coins.walletBalance.value, equals(0));
      expect(iap.lastPurchaseWasError.value, isTrue);
      expect(
        iap.stateForProduct('coins_500', isConsumable: true),
        equals(StoreProductUiState.error),
      );
      expect(iap.reasonForProduct('coins_500'), contains('Card declined'));

      // Verified purchase grants coins across all 5 packs & completes transaction
      var expectedCoins = 0;
      for (final pkg in ShopCatalog.coinPackages) {
        final pid = 'gpa.${pkg.productId}';
        iapBackend.controller.add([
          StorePurchaseUpdate(
            productId: pkg.productId,
            purchaseId: pid,
            status: PurchaseStatus.purchased,
            verificationData: 'valid_play_token_${pkg.productId}',
            pendingCompletePurchase: true,
          ),
        ]);
        await Future<void>.delayed(Duration.zero);
        expectedCoins += pkg.coins;
        expect(coins.walletBalance.value, equals(expectedCoins));
        expect(iapBackend.completedPurchaseIds, contains(pid));
      }

      // Duplicate delivery with same purchaseID must NOT double credit
      iapBackend.controller.add([
        const StorePurchaseUpdate(
          productId: 'coins_1200',
          purchaseId: 'gpa.coins_1200',
          status: PurchaseStatus.purchased,
          verificationData: 'valid_play_token_coins_1200',
          pendingCompletePurchase: false,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(coins.walletBalance.value, equals(expectedCoins));

      // Restore Remove Ads non-consumable (disables banner/interstitial, keeps rewarded)
      await iap.restorePurchases();
      expect(iapBackend.restoreCalls, equals(2));
      iapBackend.controller.add([
        const StorePurchaseUpdate(
          productId: ShopCatalog.removeAdsProductId,
          purchaseId: 'gpa.noads',
          status: PurchaseStatus.restored,
          verificationData: 'valid_noads_token',
          pendingCompletePurchase: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(ads.adsRemoved.value, isTrue);
      expect(storage.getRemoveAdsOwned(), isTrue);
      expect(
        iap.stateForProduct(ShopCatalog.removeAdsProductId, isConsumable: false),
        equals(StoreProductUiState.purchased),
      );

      // Reinstall simulation: fresh PurchaseController restores ownership cleanly
      SharedPreferences.setMockInitialValues({});
      final freshStorage = StorageService();
      final freshTx = TransactionManager(storageService: freshStorage);
      final freshCoins = CoinManager(
        transactionManager: freshTx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await freshCoins.initialize();
      final freshAds = AdManager(
        storageService: freshStorage,
        analyticsManager: analytics,
        backend: _FakeAdBackend(),
      );
      await freshAds.initialize();
      final freshIap = IAPManager(
        transactionManager: freshTx,
        coinManager: freshCoins,
        adManager: freshAds,
        audioManager: audio,
        backend: iapBackend,
      );
      await freshIap.initialize();
      iapBackend.controller.add([
        const StorePurchaseUpdate(
          productId: ShopCatalog.removeAdsProductId,
          purchaseId: 'gpa.noads',
          status: PurchaseStatus.restored,
          verificationData: 'valid_noads_token',
          pendingCompletePurchase: false,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(freshAds.adsRemoved.value, isTrue);
      expect(freshStorage.getRemoveAdsOwned(), isTrue);

      freshIap.onClose();
      freshAds.onClose();
      iap.onClose();
      ads.onClose();
    });

    test('surfaces billing unavailable reason, missing Play Console SKUs, and never fakes prices', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();
      final ads = AdManager(
        storageService: storage,
        analyticsManager: analytics,
        backend: _FakeAdBackend(),
      );
      await ads.initialize();

      final backend = _FakeIapBackend()
        ..available = false
        ..unavailableReason = 'Play Store sign-in required';
      final iap = IAPManager(
        transactionManager: tx,
        coinManager: coins,
        adManager: ads,
        audioManager: audio,
        backend: backend,
      );
      await iap.initialize();

      expect(iap.storeAvailable.value, isFalse);
      expect(iap.localizedPriceFor('coins_500'), isNull);
      expect(iap.lastStatusMessage.value, equals('Play Store sign-in required'));
      expect(
        iap.stateForProduct('coins_500', isConsumable: true),
        equals(StoreProductUiState.unavailable),
      );
      expect(
        await iap.purchaseCoinPackage(ShopCatalog.coinPackages.first),
        isFalse,
      );
      expect(coins.walletBalance.value, equals(0));

      // Now store becomes available, but Play Console only has coins_500 active
      backend
        ..available = true
        ..notFoundIds = {'coins_1200', 'coins_3000', 'coins_7000', 'coins_15000', 'remove_ads'}
        ..customPrices = {'coins_500': r'$0.49'};
      await iap.refreshStoreProducts();

      expect(iap.localizedPriceFor('coins_500'), equals(r'$0.49'));
      expect(iap.localizedPriceFor('coins_1200'), isNull);
      expect(
        iap.stateForProduct('coins_500', isConsumable: true),
        equals(StoreProductUiState.available),
      );
      expect(
        iap.stateForProduct('coins_1200', isConsumable: true),
        equals(StoreProductUiState.unavailable),
      );
      expect(iap.lastStatusMessage.value, contains('coins_1200'));

      iap.onClose();
      ads.onClose();
    });
  });

  group('Daily Rewards, Missions & Analytics', () {
    test('DailyRewardManager enforces 1 claim per day, advances 7-day sequence, and persists', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 4, 10, 0, 0);
      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();

      final daily = DailyRewardManager(
        storageService: storage,
        coinManager: coins,
        analyticsManager: analytics,
        clock: () => now,
      );
      await daily.initialize();

      expect(daily.canClaimToday.value, isTrue);
      expect(daily.nextRewardCoins, equals(50));

      final claimedDay1 = await daily.claimTodayReward();
      expect(claimedDay1, equals(50));
      expect(daily.canClaimToday.value, isFalse);

      // Repeat claim same day blocked
      expect(await daily.claimTodayReward(), equals(0));
      expect(coins.walletBalance.value, equals(50));

      // Next day unlocks Day 2 (100 coins)
      now = DateTime(2026, 12, 5, 9, 0, 0);
      daily.refreshAvailability();
      expect(daily.canClaimToday.value, isTrue);
      expect(daily.nextRewardCoins, equals(100));
      expect(await daily.claimTodayReward(), equals(100));
      expect(coins.walletBalance.value, equals(150));

      daily.onClose();
    });

    test('MissionManager tracks progress, unlocks rewards once, and logs analytics', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      await analytics.load();
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();

      final missions = MissionManager(
        storageService: storage,
        coinManager: coins,
      );
      await missions.initialize(unlockedNonDefaultBirds: 0, totalGamesPlayed: 0);

      await missions.recordCoinsCollected(55);
      await missions.recordGameCompleted();
      await missions.recordGameCompleted();
      await missions.recordGameCompleted();
      await missions.recordBirdUnlocked(1);

      expect(missions.claimableCount.value, equals(3)); // coins_50, play_3, unlock_bird

      final r1 = await missions.claimMissionReward('mission_coins_50');
      expect(r1, equals(60));
      // Cannot double-claim mission
      expect(await missions.claimMissionReward('mission_coins_50'), equals(0));
      expect(coins.walletBalance.value, equals(60));

      await analytics.logGameSessionStart();
      expect(analytics.eventCounts['game_session_start'], equals(1));

      // Achievement milestone (bestScore >= 25) claims +500 coins
      await missions.recordGameCompleted(runScore: 30);
      final achCoins = await missions.claimMissionReward('ach_score_25_best');
      expect(achCoins, equals(500));
      expect(coins.walletBalance.value, equals(560));
    });

    test('GameController integrates Revive and Double Coins cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
      final analytics = AnalyticsManager(storageService: storage);
      final tx = TransactionManager(storageService: storage);
      final coins = CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      );
      await coins.initialize();
      final settings = SettingsController(
        storageService: storage,
        audioManager: audio,
      );
      await settings.initialize();
      final gameCtrl = GameController(
        settingsController: settings,
        coinManager: coins,
        analyticsManager: analytics,
      );

      gameCtrl.prepareNewRun();
      gameCtrl.startPlaying();
      await gameCtrl.onCoinCollected();
      await gameCtrl.onCoinCollected();
      expect(coins.runCoinsCollected.value, equals(2));

      await gameCtrl.triggerGameOver();
      expect(gameCtrl.playState.value, equals(GamePlayState.gameOver));

      final doubled = await coins.doubleRunCoinsAfterAd(rewardEventId: 'rev1');
      expect(doubled.success, isTrue);
      expect(coins.runCoinsCollected.value, equals(4));
      expect(coins.walletBalance.value, equals(4));

      // Duplicate 2x blocked
      final dupDouble = await coins.doubleRunCoinsAfterAd(rewardEventId: 'rev2');
      expect(dupDouble.success, isFalse);

      gameCtrl.onReviveUsed();
      expect(gameCtrl.hasRevivedThisRun.value, isTrue);
      expect(gameCtrl.playState.value, equals(GamePlayState.playing));

      settings.onClose();
    });
  });
}
