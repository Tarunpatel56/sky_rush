import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/transaction_manager.dart';

class _CountingStorageService extends StorageService {
  int intWrites = 0;
  int boolWrites = 0;
  int jsonWrites = 0;
  int stringListWrites = 0;
  int stringWrites = 0;

  int get totalWrites =>
      intWrites + boolWrites + jsonWrites + stringListWrites + stringWrites;

  void resetCounts() {
    intWrites = 0;
    boolWrites = 0;
    jsonWrites = 0;
    stringListWrites = 0;
    stringWrites = 0;
  }

  @override
  Future<void> setBestScore(int value) async {
    intWrites++;
    await super.setBestScore(value);
  }

  @override
  Future<void> setTotalGamesPlayed(int count) async {
    intWrites++;
    await super.setTotalGamesPlayed(count);
  }

  @override
  Future<void> setTotalScoreAccumulated(int value) async {
    intWrites++;
    await super.setTotalScoreAccumulated(value);
  }

  @override
  Future<void> setTotalPlaySeconds(int value) async {
    intWrites++;
    await super.setTotalPlaySeconds(value);
  }

  @override
  Future<void> setJsonMap(String key, Map<String, dynamic> map) async {
    jsonWrites++;
    await super.setJsonMap(key, map);
  }

  @override
  Future<void> setSelectedSkinId(String skinId) async {
    stringWrites++;
    await super.setSelectedSkinId(skinId);
  }

  @override
  Future<void> setUnlockedSkins(Set<String> skinIds) async {
    stringListWrites++;
    await super.setUnlockedSkins(skinIds);
  }
}

class _NoopAudioHandle implements AudioPlayerHandle {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Phase 7: 10-minute (36,000 frames) Flame soak, coin/obstacle pooling & skin switch benchmark', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = _CountingStorageService();
    await storage.init();

    final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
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
      transactionId: 'bench_seed',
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
    expect(skinMgr.unlockedSkinIds.length, equals(20));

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
    final gameCtrl = GameController(
      settingsController: settings,
      coinManager: coinMgr,
      skinManager: skinMgr,
      missionManager: missionMgr,
      analyticsManager: analytics,
    );

    final game = SkyRushGame(
      gameController: gameCtrl,
      skinManager: skinMgr,
      random: math.Random(42),
    );
    game.onGameResize(Vector2(450, 800));
    await game.onLoad();
    game.handleTap();

    const dt = 1.0 / 60.0;
    for (var i = 0; i < 180; i++) {
      if (i % 24 == 0) game.handleTap();
      game.update(dt);
    }

    storage.resetCounts();
    final startRss = ProcessInfo.currentRss;
    final frameMicros = List<int>.filled(36000, 0);
    final sw = Stopwatch();

    var restarts = 0;
    var activeFlightWrites = 0;
    var skinIdx = 0;

    for (var i = 0; i < 36000; i++) {
      final obstacles = game.activeObstacles;
      double targetY = 340.0;
      for (final o in obstacles) {
        if (o.centerX + 40 >= game.bird.position.x) {
          targetY = o.gapCenterY;
          break;
        }
      }

      if (gameCtrl.playState.value == GamePlayState.gameOver) {
        restarts++;
        skinIdx = (skinIdx + 1) % BirdSkinCatalog.allSkins.length;
        await skinMgr.equipSkin(BirdSkinCatalog.allSkins[skinIdx].id);
        game.restartGame();
        game.handleTap();
      } else {
        final beforeWrites = storage.totalWrites;
        if (game.bird.position.y > targetY + 18 && game.bird.velocityY > -40) {
          game.handleTap();
        }
        sw
          ..reset()
          ..start();
        game.update(dt);
        if (i % 10 == 0) {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder);
          game.render(canvas);
          final pic = recorder.endRecording();
          pic.dispose();
        }
        sw.stop();
        frameMicros[i] = sw.elapsedMicroseconds;
        if (gameCtrl.playState.value == GamePlayState.playing) {
          activeFlightWrites += storage.totalWrites - beforeWrites;
        }
      }
      if (i % 300 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    await gameCtrl.flushProgress();
    final endRss = ProcessInfo.currentRss;
    final sorted = List<int>.from(frameMicros)..sort();
    final avgUs = frameMicros.reduce((a, b) => a + b) / frameMicros.length;
    final p95Us = sorted[(sorted.length * 0.95).floor()];
    final p99Us = sorted[(sorted.length * 0.99).floor()];
    final maxUs = sorted.last;

    // Assertions ensuring true zero-churn active flight & clean ceiling
    expect(activeFlightWrites, equals(0));
    expect(game.world.children.length, lessThan(40));
    expect(coinMgr.walletBalance.value, greaterThan(0));

    // ignore: avoid_print
    print(
      'AFTER_BENCHMARK|frames=36000|avgUs=${avgUs.toStringAsFixed(1)}'
      '|p95Us=$p95Us|p99Us=$p99Us|maxUs=$maxUs'
      '|activeFlightWrites=$activeFlightWrites|totalStorageWrites=${storage.totalWrites}(int=${storage.intWrites},json=${storage.jsonWrites},str=${storage.stringWrites})'
      '|restarts=$restarts|worldChildren=${game.world.children.length}'
      '|rssDeltaMB=${((endRss - startRss) / (1024 * 1024)).toStringAsFixed(2)}'
      '|rssEndMB=${(endRss / (1024 * 1024)).toStringAsFixed(2)}',
    );
  });
}
