import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/app/app.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';
import 'package:sky_rush/screens/gameplay/gameplay_screen.dart';
import 'package:sky_rush/screens/home/home_screen.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/transaction_manager.dart';

class _BenchAudioHandle implements AudioPlayerHandle {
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

class _BenchAdBackend implements AdBackend {
  int _seq = 0;
  @override
  Future<void> initializeSdk() async {}
  @override
  Future<bool> loadRewardedAd(String adUnitId) async => true;
  @override
  Future<AdShowResult> showRewardedAd() async => AdShowResult(
        shown: true,
        rewardGranted: true,
        rewardEventId: 'bench_rew_${++_seq}',
      );
  @override
  Future<bool> loadInterstitialAd(String adUnitId) async => true;
  @override
  Future<bool> showInterstitialAd() async => true;
  @override
  void disposeInterstitial() {}
  @override
  void dispose() {}
}

class _BenchIapBackend extends IapBackend {
  final _ctrl = StreamController<List<StorePurchaseUpdate>>.broadcast();
  @override
  Stream<List<StorePurchaseUpdate>> get purchaseStream => _ctrl.stream;
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<StoreQueryOutput> queryProducts(Set<String> ids) async =>
      const StoreQueryOutput(products: [], notFoundIds: []);
  @override
  Future<bool> buyConsumable(StoreProductItem p) async => false;
  @override
  Future<bool> buyNonConsumable(StoreProductItem p) async => false;
  @override
  Future<void> completePurchase(StorePurchaseUpdate p) async {}
  @override
  Future<void> restorePurchases() async {}
  @override
  void dispose() => _ctrl.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Profile 1: 60-minute (216,000 frames) session, 20 restarts, 20 ads, and 25ms frame stress', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.init();

    final audio = AudioManager(handleFactory: () => _BenchAudioHandle());
    final analytics = AnalyticsManager(storageService: storage);
    final tx = TransactionManager(storageService: storage);
    final coinMgr = CoinManager(
      transactionManager: tx,
      audioManager: audio,
      analyticsManager: analytics,
    );
    await coinMgr.initialize();
    await coinMgr.grantBonusCoins(
      amount: 1000000,
      transactionId: 'seed',
      sourceLabel: 'bench',
    );
    final skinMgr = BirdSkinManager(
      storageService: storage,
      transactionManager: tx,
      coinManager: coinMgr,
      audioManager: audio,
      analyticsManager: analytics,
    );
    await skinMgr.initialize();
    for (final s in BirdSkinCatalog.allSkins.skip(1)) {
      await skinMgr.purchaseSkin(s.id);
    }
    final missionMgr = MissionManager(
      storageService: storage,
      coinManager: coinMgr,
    );
    await missionMgr.initialize(
      unlockedNonDefaultBirds: 19,
      totalGamesPlayed: 0,
    );
    final settings = SettingsController(
      storageService: storage,
      audioManager: audio,
    );
    var now = DateTime(2026, 1, 1);
    final adMgr = AdManager(
      storageService: storage,
      analyticsManager: analytics,
      audioManager: audio,
      backend: _BenchAdBackend(),
      clock: () => now,
      isGameplayActiveChecker: () => false,
    );
    await adMgr.initialize();

    final gameCtrl = GameController(
      settingsController: settings,
      coinManager: coinMgr,
      skinManager: skinMgr,
      missionManager: missionMgr,
      adManager: adMgr,
      analyticsManager: analytics,
    );

    final game = SkyRushGame(
      gameController: gameCtrl,
      skinManager: skinMgr,
      random: math.Random(99),
    );
    game.onGameResize(Vector2(450, 800));
    await game.onLoad();

    // --- Part A: 20 Consecutive Restarts + Pause/Resume + Ad Stress ---
    final runAvgUs = <double>[];
    final runRssMb = <double>[];
    final runChildren = <int>[];
    final sw = Stopwatch();

    for (var run = 0; run < 20; run++) {
      game.restartGame();
      game.world.updateTree(0);
      game.handleTap();

      final samples = <int>[];
      for (var f = 0; f < 300; f++) {
        if (f == 120) {
          game.pauseGameplay();
          game.update(1 / 60);
          game.resumeGameplay();
        }
        final obstacles = game.activeObstacles;
        double targetY = 340.0;
        for (final o in obstacles) {
          if (o.centerX + 40 >= game.bird.position.x) {
            targetY = o.gapCenterY;
            break;
          }
        }
        if (gameCtrl.playState.value == GamePlayState.gameOver) {
          if (run % 2 == 0) {
            await adMgr.showRewardedAd(
              placement: 'revive',
              onRewardEarned: (_) async => game.reviveAfterAd(),
            );
          } else {
            break;
          }
        }
        if (game.bird.position.y > targetY + 14 && game.bird.velocityY > -40) {
          game.handleTap();
        }
        sw
          ..reset()
          ..start();
        game.update(1 / 60);
        if (f % 10 == 0) {
          final rec = PictureRecorder();
          final canvas = Canvas(rec);
          game.render(canvas);
          rec.endRecording().dispose();
        }
        sw.stop();
        samples.add(sw.elapsedMicroseconds);
      }
      await gameCtrl.triggerGameOver();
      now = now.add(const Duration(seconds: 100));
      await gameCtrl.maybeShowInterstitialBetweenSessions();

      runAvgUs.add(samples.reduce((a, b) => a + b) / samples.length);
      runRssMb.add(ProcessInfo.currentRss / (1024 * 1024));
      runChildren.add(game.world.children.length);
    }

    // --- Part B: 60-Minute Continuous Play (216,000 frames) ---
    game.restartGame();
    game.handleTap();
    final earlyUs = <int>[];
    final midUs = <int>[];
    final lateUs = <int>[];
    final slowFrameUs = <int>[];
    final start60Rss = ProcessInfo.currentRss / (1024 * 1024);

    for (var i = 0; i < 216000; i++) {
      if (gameCtrl.playState.value == GamePlayState.gameOver) {
        game.restartGame();
        game.handleTap();
      }
      final obstacles = game.activeObstacles;
      double targetY = 340.0;
      for (final o in obstacles) {
        if (o.centerX + 40 >= game.bird.position.x) {
          targetY = o.gapCenterY;
          break;
        }
      }
      if (game.bird.position.y > targetY + 14 && game.bird.velocityY > -40) {
        game.handleTap();
      }
      // Every 10th frame in sample windows tests mild 25ms lag frame behavior too
      final dt = (i % 10 == 5) ? 0.025 : (1.0 / 60.0);
      sw
        ..reset()
        ..start();
      game.update(dt);
      if (i % 30 == 0) {
        final rec = PictureRecorder();
        final canvas = Canvas(rec);
        game.render(canvas);
        rec.endRecording().dispose();
      }
      sw.stop();

      if (i < 7200) {
        earlyUs.add(sw.elapsedMicroseconds);
      } else if (i >= 100000 && i < 107200) {
        midUs.add(sw.elapsedMicroseconds);
      } else if (i >= 208800) {
        lateUs.add(sw.elapsedMicroseconds);
      }
      if (i < 3600 && i % 10 == 5) {
        slowFrameUs.add(sw.elapsedMicroseconds);
      }
      if (i % 3600 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    final end60Rss = ProcessInfo.currentRss / (1024 * 1024);
    double mean(List<int> xs) => xs.reduce((a, b) => a + b) / xs.length;
    int pct(List<int> xs, double p) {
      final s = List<int>.from(xs)..sort();
      return s[(s.length * p).floor().clamp(0, s.length - 1)];
    }

    // ignore: avoid_print
    print(
      'STRESS_RESTARTS|r1Avg=${runAvgUs.first.toStringAsFixed(1)}|r20Avg=${runAvgUs.last.toStringAsFixed(1)}'
      '|r1Rss=${runRssMb.first.toStringAsFixed(2)}|r20Rss=${runRssMb.last.toStringAsFixed(2)}'
      '|r1Children=${runChildren.first}|r20Children=${runChildren.last}|maxChildren=${runChildren.reduce(math.max)}',
    );
    // ignore: avoid_print
    print(
      'STRESS_60MIN|earlyAvg=${mean(earlyUs).toStringAsFixed(1)}|earlyP99=${pct(earlyUs, 0.99)}'
      '|midAvg=${mean(midUs).toStringAsFixed(1)}|midP99=${pct(midUs, 0.99)}'
      '|lateAvg=${mean(lateUs).toStringAsFixed(1)}|lateP99=${pct(lateUs, 0.99)}'
      '|slow25msAvg=${mean(slowFrameUs).toStringAsFixed(1)}'
      '|rssStart=${start60Rss.toStringAsFixed(2)}|rssEnd=${end60Rss.toStringAsFixed(2)}'
      '|deltaMB=${(end60Rss - start60Rss).toStringAsFixed(2)}'
      '|worldChildren=${game.world.children.length}',
    );
  });

  testWidgets('Profile 2: 10 Home <-> Gameplay route cycles & background ticker leak check', (tester) async {
    Get.reset();
    SharedPreferences.setMockInitialValues({
      'sky_rush_name_setup_done_v1': true,
    });
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = StorageService();
    final audio = AudioManager(handleFactory: () => _BenchAudioHandle());
    final adBackend = _BenchAdBackend();
    final iapBackend = _BenchIapBackend();

    await tester.pumpWidget(
      SkyRushApp(
        storageService: storage,
        audioManager: audio,
        adBackend: adBackend,
        iapBackend: iapBackend,
        splashDuration: const Duration(milliseconds: 20),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(HomeScreen), findsOneWidget);

    final pumpTimesMs = <int>[];
    final rssSamples = <double>[];
    final sw = Stopwatch();

    for (var visit = 0; visit < 10; visit++) {
      sw
        ..reset()
        ..start();
      await tester.tap(find.text('PLAY'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      sw.stop();
      pumpTimesMs.add(sw.elapsedMilliseconds);

      expect(find.byType(GameplayScreen), findsOneWidget);

      // Simulate flight + Game Over + Home transition
      final ctrl = Get.find<GameController>();
      ctrl.startPlaying();
      ctrl.incrementScore();
      await ctrl.triggerGameOver();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('HOME'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      rssSamples.add(ProcessInfo.currentRss / (1024 * 1024));
    }

    // Check off-route tickers stay completely stopped after 10 route visits
    await tester.tap(find.text('PLAY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final gameCtrl = Get.find<GameController>();
    gameCtrl.startPlaying();
    await tester.pump();

    // Pause gameplay -> Flame engine & all off-route HomeScreen tickers must be idle
    gameCtrl.pauseGame();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    final hasScheduledWhilePaused = SchedulerBinding.instance.hasScheduledFrame;
    expect(hasScheduledWhilePaused, isFalse);

    // Lifecycle background -> resume
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    // ignore: avoid_print
    print(
      'STRESS_ROUTES|visits=10|visit1Ms=${pumpTimesMs.first}|visit10Ms=${pumpTimesMs.last}'
      '|visit1Rss=${rssSamples.first.toStringAsFixed(2)}|visit10Rss=${rssSamples.last.toStringAsFixed(2)}'
      '|scheduledFrameWhilePaused=$hasScheduledWhilePaused',
    );
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    Get.reset();
  });
}
