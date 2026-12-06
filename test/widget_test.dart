import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/app/app.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/coin_package_data.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';
import 'package:sky_rush/screens/bird_shop/bird_shop_screen.dart';
import 'package:sky_rush/screens/coin_shop/coin_shop_screen.dart';
import 'package:sky_rush/screens/gameplay/gameplay_screen.dart';
import 'package:sky_rush/screens/home/home_screen.dart';
import 'package:sky_rush/screens/how_to_play/how_to_play_screen.dart';
import 'package:sky_rush/screens/missions/missions_screen.dart';
import 'package:sky_rush/screens/player_setup/player_setup_screen.dart';
import 'package:sky_rush/screens/settings/settings_screen.dart';
import 'package:sky_rush/widgets/banner_ad_widget.dart';

class _TestAudioHandle implements AudioPlayerHandle {
  @override
  Future<void> dispose() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> playAsset(String assetPath) async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> setPlayerMode(dynamic mode) async {}
  @override
  Future<void> setReleaseMode(dynamic mode) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> stop() async {}
}

class _WidgetTestAdBackend implements AdBackend {
  int _rewardSeq = 0;
  Completer<bool>? pendingInterstitial;
  int interstitialCalls = 0;

  @override
  Future<void> initializeSdk() async {}
  @override
  Future<bool> loadRewardedAd(String adUnitId) async => true;
  @override
  Future<AdShowResult> showRewardedAd() async => AdShowResult(
        shown: true,
        rewardGranted: true,
        rewardEventId: 'widget_test_rew_${++_rewardSeq}',
      );
  @override
  Future<bool> loadInterstitialAd(String adUnitId) async => true;
  @override
  Future<bool> showInterstitialAd() async {
    interstitialCalls++;
    final pending = pendingInterstitial;
    if (pending != null) {
      return pending.future;
    }
    return true;
  }
  @override
  void disposeInterstitial() {}
  @override
  void dispose() {}
}

class _WidgetTestIapBackend extends IapBackend {
  _WidgetTestIapBackend({
    this.available = false,
    this.products = const [],
  });

  final bool available;
  final List<StoreProductItem> products;
  final StreamController<List<StorePurchaseUpdate>> _stream =
      StreamController<List<StorePurchaseUpdate>>.broadcast();

  @override
  Stream<List<StorePurchaseUpdate>> get purchaseStream => _stream.stream;
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<StoreQueryOutput> queryProducts(Set<String> productIds) async =>
      StoreQueryOutput(products: products, notFoundIds: const []);
  @override
  Future<bool> buyConsumable(StoreProductItem product) async => available;
  @override
  Future<bool> buyNonConsumable(StoreProductItem product) async => available;
  @override
  Future<void> completePurchase(StorePurchaseUpdate purchase) async {}
  @override
  Future<void> restorePurchases() async {}
  void emitUpdates(List<StorePurchaseUpdate> updates) => _stream.add(updates);
  @override
  void dispose() => _stream.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    Get.reset();
  });

  Future<void> pumpSkyRushApp(
    WidgetTester tester, {
    Key? appKey,
    Size surfaceSize = const Size(412, 892),
    Duration splashDuration = const Duration(milliseconds: 50),
    IapBackend? iapBackend,
    AdBackend? adBackend,
    bool setupCompleted = true,
  }) async {
    if (setupCompleted) {
      SharedPreferences.setMockInitialValues({
        AppConstants.keyNameSetupCompleted: true,
        AppConstants.keyPlayerDisplayName: 'TestPilot',
      });
    } else {
      SharedPreferences.setMockInitialValues({});
    }
    tester.view.physicalSize = surfaceSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = StorageService();
    final audio = AudioManager(handleFactory: () => _TestAudioHandle());

    await tester.pumpWidget(
      SkyRushApp(
        key: appKey,
        storageService: storage,
        audioManager: audio,
        adBackend: adBackend ?? _WidgetTestAdBackend(),
        iapBackend: iapBackend ?? _WidgetTestIapBackend(),
        splashDuration: splashDuration,
      ),
    );
  }

  Future<void> pumpPastSplash(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('First launch opens Player Setup once and saves nickname for future launches', (tester) async {
    await pumpSkyRushApp(tester, setupCompleted: false);

    expect(find.text('SKY RUSH'), findsOneWidget);
    await pumpPastSplash(tester);

    expect(find.byType(PlayerSetupScreen), findsOneWidget);
    expect(find.text('PILOT PROFILE'), findsNothing);
    expect(find.textContaining('Local vs'), findsNothing);
    expect(find.text('Enter Your Name'), findsOneWidget);
    expect(find.text('Sign in with Google Play Games'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('player_name_input')),
      'CloudRunner',
    );
    await tester.tap(find.byKey(const Key('save_player_name_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      Get.find<SettingsController>().localPlayerName.value,
      equals('CloudRunner'),
    );
    expect(
      Get.find<SettingsController>().hasCompletedPlayerSetup.value,
      isTrue,
    );
  });

  testWidgets('Splash screen launches and navigates cleanly to Home screen after setup', (tester) async {
    await pumpSkyRushApp(tester, setupCompleted: true);

    expect(find.text('SKY RUSH'), findsOneWidget);
    expect(find.text('WARMING UP WINGS...'), findsOneWidget);

    await pumpPastSplash(tester);

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SkyBannerAdWidget), findsOneWidget);
    expect(find.text('PLAY'), findsOneWidget);
    expect(find.text('BIRD SHOP'), findsOneWidget);
    expect(find.text('COIN SHOP'), findsOneWidget);
    expect(find.text('DAILY'), findsOneWidget);
    expect(find.text('MISSIONS'), findsOneWidget);
  });

  testWidgets('Home navigates to Bird Shop, Coin Shop, Daily Rewards, Missions, How To Play, and Settings', (tester) async {
    await pumpSkyRushApp(tester);
    await pumpPastSplash(tester);

    // Daily Rewards popup
    await tester.tap(find.text('DAILY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('DAILY REWARDS'), findsOneWidget);
    await tester.tap(find.text('CLAIM +50 COINS'));
    await tester.pump();
    expect(find.text('Claimed +50 Coins!'), findsOneWidget);
    await tester.tap(find.text('CLOSE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Bird Shop shows 20 skins, rarity filters, and handles insufficient coins cleanly
    await tester.tap(find.text('BIRD SHOP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(BirdShopScreen), findsOneWidget);
    expect(find.byType(SkyBannerAdWidget), findsOneWidget);
    expect(find.text('Classic Bird'), findsWidgets);
    expect(find.text('ALL (20)'), findsOneWidget);
    await tester.tap(find.text('LEGENDARY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Diamond Bird'), findsWidgets);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Coin Shop shows Watch Ad +50, Remove Ads, explicit UNAVAILABLE (never STORE N/A)
    await tester.tap(find.text('COIN SHOP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(CoinShopScreen), findsOneWidget);
    expect(find.byType(SkyBannerAdWidget), findsOneWidget);
    expect(find.text('FREE +50 COINS'), findsOneWidget);
    expect(find.text('Remove Ads'), findsOneWidget);
    expect(find.text('STORE N/A'), findsNothing);
    expect(find.text('UNAVAILABLE'), findsNWidgets(6));
    await tester.tap(find.text('WATCH AD'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('+50 bonus coins added!'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Missions screen
    await tester.tap(find.text('MISSIONS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(MissionsScreen), findsOneWidget);
    expect(find.text('Coin Gatherer'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // How To Play
    await tester.tap(find.text('HOW TO PLAY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(HowToPlayScreen), findsOneWidget);
    expect(find.textContaining('Tap to Fly'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Settings
    await tester.tap(find.text('SETTINGS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Sound Effects'), findsOneWidget);
  });

  testWidgets('Gameplay screen supports Play, Tap, Coins, Pause, Resume, Revive, and Game Over', (tester) async {
    await pumpSkyRushApp(tester);
    await pumpPastSplash(tester);

    final gameCtrl = Get.find<GameController>();
    final skinMgr = Get.find<BirdSkinManager>();

    final game = SkyRushGame(
      gameController: gameCtrl,
      skinManager: skinMgr,
      random: math.Random(42),
    );

    Get.to<void>(() => GameplayScreen(gameOverride: game));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('TAP TO FLY!'), findsOneWidget);
    expect(find.byType(SkyBannerAdWidget), findsNothing);

    game.handleTap();
    await tester.pump();
    expect(gameCtrl.playState.value, equals(GamePlayState.playing));
    expect(find.text('TAP TO FLY!'), findsNothing);
    expect(find.byType(SkyBannerAdWidget), findsNothing);

    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.text('PAUSED'), findsOneWidget);

    await tester.tap(find.text('RESUME'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(gameCtrl.playState.value, equals(GamePlayState.playing));

    await gameCtrl.onCoinCollected();
    gameCtrl.incrementScore();
    gameCtrl.incrementScore();
    await gameCtrl.triggerGameOver();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('GAME OVER'), findsOneWidget);
    expect(find.text('NEW HIGH SCORE!'), findsOneWidget);
    expect(find.text('REVIVE (AD)'), findsOneWidget);
    expect(find.text('2X COINS (AD)'), findsOneWidget);
    expect(find.byType(SkyBannerAdWidget), findsNothing);

    // Double coins once via Rewarded Ad
    await tester.tap(find.text('2X COINS (AD)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('2X COINS (AD)'), findsNothing);

    // Revive once via Rewarded Ad, then confirm Revive cannot repeat on 2nd crash
    await tester.tap(find.text('REVIVE (AD)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(gameCtrl.playState.value, equals(GamePlayState.playing));
    expect(gameCtrl.hasRevivedThisRun.value, isTrue);

    await gameCtrl.triggerGameOver();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('REVIVE (AD)'), findsNothing);

    await tester.tap(find.text('PLAY AGAIN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(gameCtrl.playState.value, equals(GamePlayState.ready));
    expect(gameCtrl.score.value, equals(0));
  });

  testWidgets('UI renders cleanly without overflow on compact phone (320x568)', (tester) async {
    await pumpSkyRushApp(
      tester,
      appKey: const ValueKey('compact_monetized'),
      surfaceSize: const Size(320, 568),
    );
    await pumpPastSplash(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    Get.toNamed(AppRoutes.birdShop);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(BirdShopScreen), findsOneWidget);
    expect(find.byType(SkyBannerAdWidget), findsOneWidget);
    expect(tester.takeException(), isNull);

    Get.toNamed(AppRoutes.coinShop);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(CoinShopScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    Get.toNamed(AppRoutes.missions);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(MissionsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('UI renders cleanly without overflow on large tablet (800x1280)', (tester) async {
    await pumpSkyRushApp(
      tester,
      appKey: const ValueKey('tablet_monetized'),
      surfaceSize: const Size(800, 1280),
    );
    await pumpPastSplash(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    Get.toNamed(AppRoutes.birdShop);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(BirdShopScreen), findsOneWidget);
    expect(find.byType(SkyBannerAdWidget), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Coin Shop renders localized Play prices and Purchase/Pending/Purchased/Error states cleanly', (tester) async {
    final fakeStore = _WidgetTestIapBackend(
      available: true,
      products: [
        for (final pkg in ShopCatalog.coinPackages)
          StoreProductItem(
            id: pkg.productId,
            title: pkg.title,
            description: '${pkg.coins} coins',
            price: pkg.suggestedConsolePrice,
          ),
        const StoreProductItem(
          id: ShopCatalog.removeAdsProductId,
          title: 'Remove Ads',
          description: 'Remove banners and interstitials',
          price: '₹99.00',
        ),
      ],
    );

    await pumpSkyRushApp(tester, iapBackend: fakeStore);
    await pumpPastSplash(tester);

    await tester.tap(find.text('COIN SHOP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('STORE N/A'), findsNothing);
    expect(find.text('PURCHASE'), findsNWidgets(6));
    expect(find.textContaining('₹29'), findsOneWidget);
    expect(find.textContaining('₹99.00'), findsOneWidget);

    // Emit Pending then Error on coins_500, and Purchased on remove_ads
    fakeStore.emitUpdates(const [
      StorePurchaseUpdate(
        productId: 'coins_500',
        purchaseId: 'wt.pending',
        status: PurchaseStatus.pending,
        verificationData: 'tok',
        pendingCompletePurchase: false,
      ),
    ]);
    await tester.pump();
    expect(find.text('PENDING'), findsOneWidget);

    fakeStore.emitUpdates(const [
      StorePurchaseUpdate(
        productId: 'coins_500',
        purchaseId: 'wt.err',
        status: PurchaseStatus.error,
        verificationData: '',
        pendingCompletePurchase: false,
        errorMessage: 'Insufficient balance',
      ),
      StorePurchaseUpdate(
        productId: 'remove_ads',
        purchaseId: 'wt.noads',
        status: PurchaseStatus.purchased,
        verificationData: 'valid_noads',
        pendingCompletePurchase: false,
      ),
    ]);
    await tester.pump();
    expect(find.text('ERROR'), findsOneWidget);
    expect(find.text('PURCHASED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Gameplay pauses Flame engine during interstitial ads, lifecycle backgrounding, and handles low memory', (tester) async {
    final adBackend = _WidgetTestAdBackend();
    await pumpSkyRushApp(tester, adBackend: adBackend);
    await pumpPastSplash(tester);

    final gameCtrl = Get.find<GameController>();
    final skinMgr = Get.find<BirdSkinManager>();
    final ads = Get.find<AdManager>();
    final game = SkyRushGame(
      gameController: gameCtrl,
      skinManager: skinMgr,
      random: math.Random(11),
    );

    Get.to<void>(() => GameplayScreen(gameOverride: game));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Lifecycle backgrounding while flying auto-pauses into PauseOverlay cleanly
    game.handleTap();
    await tester.pump();
    expect(gameCtrl.playState.value, equals(GamePlayState.playing));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(gameCtrl.playState.value, equals(GamePlayState.paused));
    expect(game.paused, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(gameCtrl.playState.value, equals(GamePlayState.paused));
    await tester.tap(find.text('RESUME'));
    await tester.pump();
    expect(gameCtrl.playState.value, equals(GamePlayState.playing));

    // Trigger 2 Game Overs below interstitial threshold
    await gameCtrl.triggerGameOver();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('PLAY AGAIN'));
    await tester.pump();

    game.handleTap();
    await gameCtrl.triggerGameOver();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('PLAY AGAIN'));
    await tester.pump();

    // 3rd run Game Over -> hold Interstitial open to verify Flame engine pauses behind ad
    final gate = Completer<bool>();
    adBackend.pendingInterstitial = gate;
    game.handleTap();
    await gameCtrl.triggerGameOver();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.text('PLAY AGAIN'));
    await tester.pump();
    expect(ads.isShowingFullScreenAd.value, isTrue);
    expect(game.paused, isTrue);

    gate.complete(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(ads.isShowingFullScreenAd.value, isFalse);
    expect(gameCtrl.playState.value, equals(GamePlayState.ready));
    expect(game.paused, isFalse);

    // Low-memory pressure notification clears caches safely without crashing
    tester.binding.handleMemoryPressure();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
