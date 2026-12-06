import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/components/coin.dart';
import 'package:sky_rush/game/components/obstacle.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/coin_spawner.dart';
import 'package:sky_rush/game/managers/collision_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/transaction_manager.dart';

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

  late StorageService storage;
  late AudioManager audio;
  late AnalyticsManager analytics;
  late SettingsController settings;
  late TransactionManager tx;
  late CoinManager coinManager;
  late GameController gameController;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    await storage.init();
    audio = AudioManager(handleFactory: () => _NoopAudioHandle());
    analytics = AnalyticsManager(storageService: storage);
    settings = SettingsController(
      storageService: storage,
      audioManager: audio,
    );
    await settings.initialize();
    tx = TransactionManager(storageService: storage);
    coinManager = CoinManager(
      transactionManager: tx,
      audioManager: audio,
      analyticsManager: analytics,
    );
    await coinManager.initialize();
    gameController = GameController(
      settingsController: settings,
      coinManager: coinManager,
      analyticsManager: analytics,
    );
  });

  tearDown(() {
    settings.onClose();
  });

  group('Coin spawning quantity, spacing & trajectory alignment', () {
    test('reduces coin spawn rate across 10 consecutive gameplay sessions cleanly', () async {
      final game = SkyRushGame(
        gameController: gameController,
        random: math.Random(2026),
      );
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      var totalSpawned = 0;
      var overlappingSpawns = 0;
      var minY = double.infinity;
      var maxY = -double.infinity;

      for (var run = 0; run < 10; run++) {
        game.restartGame();
        game.world.updateTree(0);
        game.handleTap();

        var prevActive = <int>{};
        for (var frame = 0; frame < 1800; frame++) {
          if (gameController.playState.value == GamePlayState.gameOver) {
            game.restartGame();
            game.handleTap();
            prevActive.clear();
          }

          double targetY = 340.0;
          for (final obs in game.activeObstacles) {
            if (obs.centerX + 36 >= game.bird.position.x) {
              targetY = obs.gapCenterY;
              break;
            }
          }
          if (game.bird.position.y > targetY + 14 && game.bird.velocityY > -35) {
            game.handleTap();
          }
          game.update(1.0 / 60.0);

          final curActive = <int>{};
          final coins = game.activeCoins;
          for (var i = 0; i < coins.length; i++) {
            final c = coins[i];
            final id = identityHashCode(c);
            curActive.add(id);
            if (!prevActive.contains(id)) {
              totalSpawned++;
              if (c.position.y < minY) minY = c.position.y;
              if (c.position.y > maxY) maxY = c.position.y;

              for (var j = 0; j < coins.length; j++) {
                if (i == j) continue;
                final other = coins[j];
                final dx = other.position.x - c.position.x;
                final dy = other.position.y - c.position.y;
                if (dx * dx + dy * dy <
                    (GameConfig.coinRadius * 2) * (GameConfig.coinRadius * 2)) {
                  overlappingSpawns++;
                  break;
                }
              }
            }
          }
          prevActive = curActive;
        }
      }

      // 10 sessions x 30s = 300s of flight without increasing spawn frequency:
      // max 2 coins per pattern keeps total coin spawns lower than old 3-coin rates.
      expect(totalSpawned, greaterThanOrEqualTo(180));
      expect(totalSpawned, lessThanOrEqualTo(390));
      expect(overlappingSpawns, equals(0));
      expect(minY, greaterThanOrEqualTo(140.0));
      expect(maxY, lessThanOrEqualTo(GameConfig.playableHeight - 140.0));
    });

    test('caps every pattern at max 2 coins across all pattern seeds without increasing frequency', () {
      expect(CoinSpawner.maxCoinsPerPattern, equals(2));
      expect(GameConfig.coinPatternSpacing, greaterThanOrEqualTo(300.0));
      expect(GameConfig.coinSpawnChanceBetweenObstacles, lessThanOrEqualTo(0.85));

      for (var seed = 0; seed < 40; seed++) {
        final spawner = CoinSpawner(random: math.Random(seed));
        final spawnedPerStep = <int>[];
        for (var step = 0; step < 180; step++) {
          final batch = <CoinComponent>[];
          spawner.update(
            dt: 0.05,
            scrollSpeed: 170,
            worldWidth: 450,
            birdCenter: const Offset(126, 340),
            birdRadius: GameConfig.birdHitRadius,
            obstacles: const [],
            onSpawn: batch.add,
            onCollected: (_) {},
          );
          if (batch.isNotEmpty) {
            spawnedPerStep.add(batch.length);
            expect(batch.length, lessThanOrEqualTo(2));
            expect(batch.length, greaterThanOrEqualTo(1));
          }
        }
        expect(spawnedPerStep, isNotEmpty);
      }
    });

    test('aligns pattern coins to both low and high player flight trajectories', () {
      // High flight trajectory
      final highSpawner = CoinSpawner(random: math.Random(17));
      final highCoins = <CoinComponent>[];
      for (var i = 0; i < 160; i++) {
        highSpawner.update(
          dt: 0.05,
          scrollSpeed: 170,
          worldWidth: 450,
          birdCenter: const Offset(126, 200),
          birdRadius: GameConfig.birdHitRadius,
          obstacles: const [],
          onSpawn: highCoins.add,
          onCollected: (_) {},
        );
      }
      expect(highCoins, isNotEmpty);
      for (final coin in highCoins) {
        expect(coin.position.y, greaterThanOrEqualTo(176.0));
        expect(coin.position.y, lessThanOrEqualTo(355.0));
      }

      // Low flight trajectory
      final lowSpawner = CoinSpawner(random: math.Random(17));
      final lowCoins = <CoinComponent>[];
      for (var i = 0; i < 160; i++) {
        lowSpawner.update(
          dt: 0.05,
          scrollSpeed: 170,
          worldWidth: 450,
          birdCenter: const Offset(126, 490),
          birdRadius: GameConfig.birdHitRadius,
          obstacles: const [],
          onSpawn: lowCoins.add,
          onCollected: (_) {},
        );
      }
      expect(lowCoins, isNotEmpty);
      for (final coin in lowCoins) {
        expect(coin.position.y, greaterThanOrEqualTo(335.0));
        expect(coin.position.y, lessThanOrEqualTo(GameConfig.playableHeight - 168.0));
      }

      // Average altitude clearly tracks player flight height
      final highAvg =
          highCoins.map((c) => c.position.y).reduce((a, b) => a + b) /
              highCoins.length;
      final lowAvg =
          lowCoins.map((c) => c.position.y).reduce((a, b) => a + b) /
              lowCoins.length;
      expect(lowAvg - highAvg, greaterThan(120.0));
    });

    test('keeps coins accessible near obstacles and blocks unreachable bait beside pipe walls', () {
      // Even though bird flies high (y = 195), coins spawning near obstacle x=500
      // must follow its reachable gap passage (~450) instead of top pipe wall.
      final spawner = CoinSpawner(random: math.Random(55));
      final obsNearEdge = ObstaclePair(
        startX: 480,
        gapCenterY: 450,
        gapHeight: 168,
        onPassed: (_) {},
      );
      final edgeSpawnPositions = <Offset>[];
      for (var step = 0; step < 100; step++) {
        obsNearEdge.configure(
          startX: 480,
          gapCenterY: 450,
          gapHeight: 168,
          onPassed: (_) {},
        );
        spawner.update(
          dt: 0.05,
          scrollSpeed: 200,
          worldWidth: 450,
          birdCenter: const Offset(126, 195),
          birdRadius: GameConfig.birdHitRadius,
          obstacles: [obsNearEdge],
          onSpawn: (c) => edgeSpawnPositions.add(Offset(c.position.x, c.position.y)),
          onCollected: (_) {},
        );
      }

      expect(edgeSpawnPositions, isNotEmpty);
      final horizontalClear = GameConfig.coinRadius + 24.0;
      for (final center in edgeSpawnPositions) {
        expect(
          CollisionManager.circleIntersectsRect(
            center,
            horizontalClear,
            obsNearEdge.topBodyRect,
          ),
          isFalse,
        );
        expect(
          CollisionManager.circleIntersectsRect(
            center,
            horizontalClear,
            obsNearEdge.topCapRect,
          ),
          isFalse,
        );
        expect(
          CollisionManager.circleIntersectsRect(
            center,
            horizontalClear,
            obsNearEdge.bottomCapRect,
          ),
          isFalse,
        );
        expect(
          CollisionManager.circleIntersectsRect(
            center,
            horizontalClear,
            obsNearEdge.bottomBodyRect,
          ),
          isFalse,
        );
        // Never behind/inside pipe X-band and strictly inside obstacle's reachable corridor
        expect(
          center.dx,
          greaterThan(
            obsNearEdge.x + GameConfig.obstacleCapWidth + horizontalClear - 0.01,
          ),
        );
        expect(center.dy, greaterThanOrEqualTo(obsNearEdge.gapTop + GameConfig.coinRadius + 14.0));
        expect(center.dy, lessThanOrEqualTo(obsNearEdge.gapBottom - GameConfig.coinRadius - 14.0));
      }
    });

    test('spawns coins cleanly across high, mid, and low obstacle heights with full physics reachability', () async {
      // Test extreme obstacle altitudes directly: high (205), mid (340), low (490)
      for (final gapY in [205.0, 340.0, 490.0]) {
        final spawner = CoinSpawner(random: math.Random(19));
        final spawnedPositions = <Offset>[];
        final obs = ObstaclePair(
          startX: 480,
          gapCenterY: gapY,
          gapHeight: GameConfig.minGapHeight,
          onPassed: (_) {},
        );
        for (var step = 0; step < 140; step++) {
          obs.configure(
            startX: 480,
            gapCenterY: gapY,
            gapHeight: GameConfig.minGapHeight,
            onPassed: (_) {},
          );
          spawner.update(
            dt: 0.05,
            scrollSpeed: 190,
            worldWidth: 450,
            birdCenter: Offset(126, gapY),
            birdRadius: GameConfig.birdHitRadius,
            obstacles: [obs],
            obstacleSpacing: GameConfig.minObstacleSpacing,
            onSpawn: (c) => spawnedPositions.add(Offset(c.position.x, c.position.y)),
            onCollected: (_) {},
          );
        }
        expect(spawnedPositions, isNotEmpty);
        for (final pos in spawnedPositions) {
          expect(pos.dy, greaterThanOrEqualTo(185.0));
          expect(pos.dy, lessThanOrEqualTo(GameConfig.playableHeight - 175.0));
          expect(pos.dy, greaterThanOrEqualTo(obs.gapTop + GameConfig.coinRadius + 15.0));
          expect(pos.dy, lessThanOrEqualTo(obs.gapBottom - GameConfig.coinRadius - 15.0));
          expect(
            pos.dx,
            greaterThanOrEqualTo(
              obs.x + GameConfig.obstacleCapWidth + GameConfig.coinRadius + 24.0,
            ),
          );
        }
      }

      // Simulate active bird physics pilot collecting spawned corridor & gap coins
      // while flying safely through obstacles without collisions.
      final game = SkyRushGame(
        gameController: gameController,
        random: math.Random(77),
      );
      game.onGameResize(Vector2(450, 800));
      await game.onLoad();
      game.world.updateTree(0);
      game.handleTap();

      final baselineWallet = coinManager.walletBalance.value;
      for (var frame = 0; frame < 3600; frame++) {
        if (gameController.playState.value == GamePlayState.gameOver) {
          game.restartGame();
          game.world.updateTree(0);
          game.handleTap();
        }
        double targetY = 340.0;
        for (final o in game.activeObstacles) {
          if (o.centerX + 36 >= game.bird.position.x) {
            targetY = o.gapCenterY;
            break;
          }
        }
        if (game.bird.position.y > targetY + 12 && game.bird.velocityY > -35) {
          game.handleTap();
        }
        game.update(1.0 / 60.0);

        // Every active non-gap pattern coin must keep horizontal pipe clearance
        for (final c in game.activeCoins) {
          expect(c.position.y, greaterThanOrEqualTo(140.0));
          expect(c.position.y, lessThanOrEqualTo(GameConfig.playableHeight - 140.0));
          for (final obs in game.activeObstacles) {
            final isGapCoin = (c.position.x - obs.centerX).abs() < 2.0 &&
                (c.position.y - obs.gapCenterY).abs() < 12.0;
            if (!isGapCoin) {
              expect(
                CollisionManager.circleIntersectsRect(
                  Offset(c.position.x, c.position.y),
                  GameConfig.coinRadius + 20.0,
                  obs.topBodyRect,
                ),
                isFalse,
              );
              expect(
                CollisionManager.circleIntersectsRect(
                  Offset(c.position.x, c.position.y),
                  GameConfig.coinRadius + 20.0,
                  obs.bottomBodyRect,
                ),
                isFalse,
              );
            }
          }
        }
      }
      await Future<void>.delayed(Duration.zero);
      expect(coinManager.walletBalance.value - baselineWallet, greaterThan(5));
      game.onDispose();
    });

    test('maintains consistent playable bounds across phone and tablet screen sizes', () async {
      final sizes = [
        Vector2(320, 568), // compact phone
        Vector2(390, 844), // modern tall phone
        Vector2(450, 800), // baseline 9:16
        Vector2(800, 1280), // tablet
      ];

      for (final viewport in sizes) {
        final game = SkyRushGame(
          gameController: gameController,
          random: math.Random(33),
        );
        game.onGameResize(viewport);
        await game.onLoad();
        game.handleTap();

        var spawnedForSize = 0;
        var prevActive = <int>{};
        for (var f = 0; f < 600; f++) {
          if (gameController.playState.value == GamePlayState.gameOver) {
            game.restartGame();
            game.handleTap();
            prevActive.clear();
          }
          double targetY = 340.0;
          for (final o in game.activeObstacles) {
            if (o.centerX + 36 >= game.bird.position.x) {
              targetY = o.gapCenterY;
              break;
            }
          }
          if (game.bird.position.y > targetY + 14 && game.bird.velocityY > -35) {
            game.handleTap();
          }
          game.update(1.0 / 60.0);

          final cur = <int>{};
          for (final coin in game.activeCoins) {
            cur.add(identityHashCode(coin));
            if (!prevActive.contains(identityHashCode(coin))) {
              spawnedForSize++;
              expect(coin.position.y, greaterThanOrEqualTo(140.0));
              expect(coin.position.y, lessThanOrEqualTo(GameConfig.playableHeight - 140.0));
              expect(coin.position.x, greaterThanOrEqualTo(0.0));
              expect(coin.position.x.isFinite, isTrue);
            }
          }
          prevActive = cur;
        }
        expect(spawnedForSize, greaterThan(5));
        game.onDispose();
      }
    });

    test('preserves coin collection, bonus 5x gap coin rewards, and minimum group spacing', () async {
      final game = SkyRushGame(
        gameController: gameController,
        random: math.Random(101),
      );
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();
      game.handleTap();

      expect(GameConfig.coinPatternSpacing, greaterThanOrEqualTo(300.0));
      expect(GameConfig.coinValue, equals(1));
      expect(GameConfig.bonusGapCoinValue, equals(5));

      final spawner = CoinSpawner(random: math.Random(8));
      var standardCollected = 0;
      var bonusCollected = 0;

      final gapObs = ObstaclePair(
        startX: 110,
        gapCenterY: 320,
        gapHeight: 168,
        onPassed: (_) {},
      );
      for (var attempt = 0; attempt < 25; attempt++) {
        spawner.clear();
        spawner.maybeSpawnGapCoin(
          obstacle: gapObs,
          onSpawn: (_) {},
          onCollected: (c) {
            if (c.value == GameConfig.bonusGapCoinValue) {
              bonusCollected++;
            } else {
              standardCollected++;
            }
          },
        );
        spawner.update(
          dt: 0.016,
          scrollSpeed: 0,
          worldWidth: 450,
          birdCenter: Offset(gapObs.centerX, gapObs.gapCenterY),
          birdRadius: GameConfig.birdHitRadius,
          obstacles: [gapObs],
          onSpawn: (_) {},
          onCollected: (_) {},
        );
      }
      expect(standardCollected + bonusCollected, greaterThan(5));
      expect(bonusCollected, greaterThan(0));

      // Verify runtime CoinManager credit remains unchanged
      await gameController.onCoinCollected(value: GameConfig.coinValue);
      await gameController.onCoinCollected(value: GameConfig.bonusGapCoinValue);
      expect(coinManager.runCoinsCollected.value, equals(6));
      expect(coinManager.walletBalance.value, equals(6));
    });
  });
}
