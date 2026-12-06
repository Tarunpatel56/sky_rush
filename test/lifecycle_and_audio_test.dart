import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/app/app.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';
import 'package:sky_rush/screens/gameplay/gameplay_screen.dart';
import 'package:sky_rush/screens/home/home_screen.dart';

class _TrackingAudioHandle implements AudioPlayerHandle {
  int playCount = 0;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  int disposeCount = 0;
  final List<String> playedAssets = [];

  @override
  Future<void> playAsset(String assetPath) async {
    playCount++;
    playedAssets.add(assetPath);
  }

  @override
  Future<void> pause() async {
    pauseCount++;
  }

  @override
  Future<void> resume() async {
    resumeCount++;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> setReleaseMode(ReleaseMode mode) async {}

  @override
  Future<void> setVolume(double volume) async {}
}

class _LifecycleAdBackend implements AdBackend {
  Completer<AdShowResult>? pendingRewarded;
  int disposeCount = 0;

  @override
  Future<void> initializeSdk() async {}

  @override
  Future<bool> loadRewardedAd(String adUnitId) async => true;

  @override
  Future<AdShowResult> showRewardedAd() async {
    final gate = pendingRewarded;
    if (gate != null) return gate.future;
    return const AdShowResult(
      shown: true,
      rewardGranted: true,
      rewardEventId: 'life_rew_1',
    );
  }

  @override
  Future<bool> loadInterstitialAd(String adUnitId) async => true;

  @override
  Future<bool> showInterstitialAd() async => true;

  @override
  void disposeInterstitial() {}

  @override
  void dispose() {
    disposeCount++;
  }
}

class _NoopIapBackend extends IapBackend {
  final _ctrl = StreamController<List<StorePurchaseUpdate>>.broadcast();
  @override
  Stream<List<StorePurchaseUpdate>> get purchaseStream => _ctrl.stream;
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<StoreQueryOutput> queryProducts(Set<String> productIds) async =>
      const StoreQueryOutput(products: [], notFoundIds: []);
  @override
  Future<bool> buyConsumable(StoreProductItem product) async => false;
  @override
  Future<bool> buyNonConsumable(StoreProductItem product) async => false;
  @override
  Future<void> completePurchase(StorePurchaseUpdate purchase) async {}
  @override
  Future<void> restorePurchases() async {}
  @override
  void dispose() => _ctrl.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
      'plugins.flutter.io/google_mobile_ads',
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null),
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('plugins.flutter.io/google_mobile_ads', null);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    Get.reset();
  });

  Future<(AudioManager, List<_TrackingAudioHandle>, _LifecycleAdBackend)>
      pumpApp(
    WidgetTester tester, {
    bool soundEnabled = true,
    bool musicEnabled = true,
  }) async {
    SharedPreferences.setMockInitialValues({
      'sky_rush_name_setup_done_v1': true,
      'sky_rush_sound_enabled': soundEnabled,
      'sky_rush_music_enabled': musicEnabled,
    });
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final handles = <_TrackingAudioHandle>[];
    final audio = AudioManager(
      handleFactory: () {
        final h = _TrackingAudioHandle();
        handles.add(h);
        return h;
      },
    );
    final adBackend = _LifecycleAdBackend();

    await tester.pumpWidget(
      SkyRushApp(
        storageService: StorageService(),
        audioManager: audio,
        adBackend: adBackend,
        iapBackend: _NoopIapBackend(),
        splashDuration: const Duration(milliseconds: 20),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(HomeScreen), findsOneWidget);

    return (audio, handles, adBackend);
  }

  group('Android lifecycle, background execution & audio safety', () {
    testWidgets(
      'pauses BGM & stops SFX on inactive/hidden/paused and resumes once on foreground without duplicates',
      (tester) async {
        final (audio, handles, _) = await pumpApp(tester);
        final bgm = handles.first;
        final sfxHandles = handles.skip(1).toList();

        expect(audio.isBgmActive, isTrue);
        expect(bgm.playedAssets, contains(AssetPaths.audioBgm));
        await audio.playFlap();
        expect(sfxHandles.any((h) => h.playCount > 0), isTrue);

        final stopBeforeBg =
            sfxHandles.fold<int>(0, (sum, h) => sum + h.stopCount);
        final pauseBeforeBg = bgm.pauseCount;

        // Simulate Android background transition sequence: inactive -> hidden -> paused
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        // Deduplicated: BGM paused strictly once; all SFX stopped; background playback blocked
        expect(bgm.pauseCount, equals(pauseBeforeBg + 1));
        expect(audio.isAppBackgrounded, isTrue);
        expect(audio.isBgmActive, isFalse);

        final stopAfterBg =
            sfxHandles.fold<int>(0, (sum, h) => sum + h.stopCount);
        expect(stopAfterBg, greaterThan(stopBeforeBg));

        // Any SFX triggered while backgrounded must be ignored
        final flapCountBefore =
            sfxHandles.fold<int>(0, (sum, h) => sum + h.playCount);
        await audio.playCoin();
        final flapCountAfter =
            sfxHandles.fold<int>(0, (sum, h) => sum + h.playCount);
        expect(flapCountAfter, equals(flapCountBefore));

        // Returning to foreground resumes BGM strictly once (duplicate resumed ignored)
        final resumeBefore = bgm.resumeCount;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();

        expect(audio.isAppBackgrounded, isFalse);
        expect(audio.isBgmActive, isTrue);
        expect(bgm.resumeCount, equals(resumeBefore + 1));
      },
    );

    testWidgets('never restarts audio on foreground if user had muted music',
        (tester) async {
      final (audio, handles, _) =
          await pumpApp(tester, soundEnabled: false, musicEnabled: false);
      final bgm = handles.first;

      expect(bgm.playCount, equals(0));
      expect(audio.isBgmActive, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(bgm.playCount, equals(0));
      expect(bgm.resumeCount, equals(0));

      // Even if music was initially ON and user muted via Settings before backgrounding
      final settings = Get.find<SettingsController>();
      await tester.runAsync(() => settings.toggleMusic(true));
      await tester.pump();
      expect(bgm.playCount, equals(1));
      await tester.runAsync(() => settings.toggleMusic(false));
      await tester.pump();
      final resBefore = bgm.resumeCount;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(bgm.resumeCount, equals(resBefore));
      expect(audio.isBgmActive, isFalse);
    });

    testWidgets(
      'GameplayScreen pauses Flame in all background states and resumes only when previously unpaused',
      (tester) async {
        final (audio, handles, _) = await pumpApp(tester);
        final bgm = handles.first;
        final gameCtrl = Get.find<GameController>();
        final skinMgr = Get.find<BirdSkinManager>();

        final game = SkyRushGame(
          gameController: gameCtrl,
          skinManager: skinMgr,
          random: math.Random(19),
        );
        Get.to<void>(() => GameplayScreen(gameOverride: game));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // 1. Ready state (active screen) pauses engine in background and resumes ready hover on return
        expect(gameCtrl.playState.value, equals(GamePlayState.ready));
        expect(game.paused, isFalse);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await tester.pump();
        expect(game.paused, isTrue);
        expect(audio.isBgmActive, isFalse);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(game.paused, isFalse);
        expect(audio.isBgmActive, isTrue);

        // 2. Playing state auto-pauses into PauseOverlay cleanly and stays paused on return
        game.handleTap();
        await tester.pump();
        expect(gameCtrl.playState.value, equals(GamePlayState.playing));

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        expect(gameCtrl.playState.value, equals(GamePlayState.paused));
        expect(game.paused, isTrue);

        final resumeBefore = bgm.resumeCount;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(gameCtrl.playState.value, equals(GamePlayState.paused));
        expect(game.paused, isTrue);
        expect(bgm.resumeCount, equals(resumeBefore));

        // 3. Explicit user RESUME restores gameplay & music cleanly
        await tester.tap(find.text('RESUME'));
        await tester.pump();
        expect(gameCtrl.playState.value, equals(GamePlayState.playing));
        expect(game.paused, isFalse);
        expect(audio.isBgmActive, isTrue);

        // 4. Already manually paused before background stays paused on foreground return
        game.pauseGameplay();
        await tester.pump();
        final pauseResBefore = bgm.resumeCount;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(game.paused, isTrue);
        expect(gameCtrl.playState.value, equals(GamePlayState.paused));
        expect(bgm.resumeCount, equals(pauseResBefore));
      },
    );

    testWidgets(
      'preserves fullscreen ad audio flow and stays silent if backgrounded during an ad',
      (tester) async {
        final (audio, handles, adBackend) = await pumpApp(tester);
        final bgm = handles.first;
        final ads = Get.find<AdManager>();

        final adGate = Completer<AdShowResult>();
        adBackend.pendingRewarded = adGate;

        final showFuture = ads.showRewardedAd(
          placement: 'test_coin_shop',
          onRewardEarned: (_) async {},
        );
        await tester.pump();
        expect(ads.isShowingFullScreenAd.value, isTrue);
        expect(audio.isBgmActive, isFalse);

        // AdActivity triggers Android pause -> resume while ad is still open
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        // Should NOT resume while ad is open
        expect(audio.isBgmActive, isFalse);

        final resBeforeAdClose = bgm.resumeCount;
        adGate.complete(
          const AdShowResult(
            shown: true,
            rewardGranted: true,
            rewardEventId: 'ad_done_1',
          ),
        );
        await showFuture;
        await tester.pump();
        expect(ads.isShowingFullScreenAd.value, isFalse);
        expect(audio.isBgmActive, isTrue);
        expect(bgm.resumeCount, equals(resBeforeAdClose + 1));

        // Case 2: App stays backgrounded when ad finishes -> must wait until resumed!
        final adGate2 = Completer<AdShowResult>();
        adBackend.pendingRewarded = adGate2;
        final showFuture2 = ads.showRewardedAd(
          placement: 'test_coin_shop_2',
          onRewardEarned: (_) async {},
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        adGate2.complete(
          const AdShowResult(
            shown: true,
            rewardGranted: true,
            rewardEventId: 'ad_done_2',
          ),
        );
        await showFuture2;
        await tester.pump();
        // Still backgrounded -> BGM remains silent
        expect(audio.isBgmActive, isFalse);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(audio.isBgmActive, isTrue);
      },
    );

    testWidgets(
      'AppLifecycleState.detached disposes audio players, AdManager, and stops future playback',
      (tester) async {
        final (audio, handles, adBackend) = await pumpApp(tester);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
        await tester.pump();

        expect(audio.isDisposed, isTrue);
        expect(adBackend.disposeCount, equals(1));
        for (final h in handles) {
          expect(h.disposeCount, equals(1));
        }

        // Subsequent playback calls after close must do nothing
        final playsBefore = handles.fold<int>(0, (s, h) => s + h.playCount);
        await audio.playFlap();
        await audio.startMusic();
        await audio.resumeMusic();
        final playsAfter = handles.fold<int>(0, (s, h) => s + h.playCount);
        expect(playsAfter, equals(playsBefore));
      },
    );
  });
}
