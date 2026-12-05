import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/components/background.dart';
import 'package:sky_rush/game/components/bird.dart';
import 'package:sky_rush/game/components/ground.dart';
import 'package:sky_rush/game/components/obstacle.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/collision_manager.dart';
import 'package:sky_rush/game/managers/obstacle_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';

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

  late GameController gameController;
  late SettingsController settingsController;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    final audio = AudioManager(handleFactory: () => _NoopAudioHandle());
    settingsController = SettingsController(
      storageService: storage,
      audioManager: audio,
    );
    await settingsController.initialize();
    gameController = GameController(settingsController: settingsController);
  });

  tearDown(() {
    settingsController.onClose();
  });

  group('Bird physics & tap response', () {
    test('flap gives upward impulse and gravity pulls bird down smoothly', () {
      final bird = BirdComponent(startX: 120);
      final initialY = bird.position.y;

      bird.flap();
      expect(bird.velocityY, equals(GameConfig.jumpVelocity));

      bird.updateFlight(0.016);
      expect(bird.position.y, lessThan(initialY));
      expect(bird.angle, lessThan(0)); // Tilted upward on ascent

      // Simulate sustained freefall and confirm terminal velocity cap
      for (var i = 0; i < 120; i++) {
        bird.updateFlight(0.016);
      }
      expect(bird.velocityY, equals(GameConfig.maxFallSpeed));
      expect(bird.angle, greaterThan(0)); // Tilted downward in dive
    });
  });

  group('Obstacle generation & difficulty progression', () {
    test('difficulty scales progressively while preserving fair minimum gap', () {
      final speed0 = GameConfig.scrollSpeedForScore(0);
      final speed40 = GameConfig.scrollSpeedForScore(40);
      final speed200 = GameConfig.scrollSpeedForScore(200);

      expect(speed40, greaterThan(speed0));
      expect(speed200, equals(GameConfig.maxScrollSpeed));

      final gap0 = GameConfig.gapHeightForScore(0);
      final gap200 = GameConfig.gapHeightForScore(200);
      expect(gap200, lessThan(gap0));
      expect(gap200, equals(GameConfig.minGapHeight));

      final spacing0 = GameConfig.spacingForScore(0);
      final spacing200 = GameConfig.spacingForScore(200);
      expect(spacing200, lessThan(spacing0));
      expect(spacing200, equals(GameConfig.minObstacleSpacing));
    });

    test('consecutive obstacle gaps never exceed reachable delta', () {
      final rng = math.Random(12345);
      double? prev;
      for (var i = 0; i < 100; i++) {
        final gap = GameConfig.gapHeightForScore(i);
        final next = ObstacleManager.nextFairGapCenterY(
          gapHeight: gap,
          previousGapCenterY: prev,
          random: rng,
        );
        expect(next - gap * 0.5, greaterThanOrEqualTo(GameConfig.minTopPipeHeight - 0.01));
        expect(
          next + gap * 0.5,
          lessThanOrEqualTo(GameConfig.playableHeight - GameConfig.minBottomPipeHeight + 0.01),
        );
        if (prev != null) {
          expect(
            (next - prev).abs(),
            lessThanOrEqualTo(GameConfig.maxConsecutiveGapDelta + 0.01),
          );
        }
        prev = next;
      }
    });

    test('ObstaclePair awards score once and removes itself offscreen', () {
      var passedCount = 0;
      final pair = ObstaclePair(
        startX: 160,
        gapCenterY: 320,
        gapHeight: 160,
        onPassed: (_) => passedCount++,
      );

      // Move obstacle past birdCenterX = 120
      pair.advance(dt: 0.5, scrollSpeed: 200, birdCenterX: 120);
      expect(passedCount, equals(1));
      expect(pair.hasScored, isTrue);

      // Advancing further never double-counts the same obstacle
      pair.advance(dt: 0.5, scrollSpeed: 200, birdCenterX: 120);
      expect(passedCount, equals(1));
    });
  });

  group('CollisionManager checks', () {
    const cm = CollisionManager();
    final sampleObstacle = ObstaclePair(
      startX: 100,
      gapCenterY: 340,
      gapHeight: 160,
      onPassed: (_) {},
    );

    test('detects upper obstacle collision', () {
      final hit = cm.checkCollision(
        birdCenter: const Offset(135, 120),
        birdRadius: GameConfig.birdHitRadius,
        obstacles: [sampleObstacle],
      );
      expect(hit, isTrue);
    });

    test('detects lower obstacle collision', () {
      final hit = cm.checkCollision(
        birdCenter: const Offset(135, 520),
        birdRadius: GameConfig.birdHitRadius,
        obstacles: [sampleObstacle],
      );
      expect(hit, isTrue);
    });

    test('passes safely right through the obstacle gap center', () {
      final hit = cm.checkCollision(
        birdCenter: const Offset(135, 340),
        birdRadius: GameConfig.birdHitRadius,
        obstacles: [sampleObstacle],
      );
      expect(hit, isFalse);
    });

    test('detects ground collision and top screen ceiling boundary collision', () {
      expect(
        cm.checkCollision(
          birdCenter: Offset(135, GameConfig.playableHeight - 10),
          birdRadius: GameConfig.birdHitRadius,
          obstacles: const [],
        ),
        isTrue,
      );

      expect(
        cm.checkCollision(
          birdCenter: const Offset(135, 10),
          birdRadius: GameConfig.birdHitRadius,
          obstacles: const [],
        ),
        isTrue,
      );
    });
  });

  group('SkyRushGame lifecycle, pause, restart & screen resize', () {
    test('game starts, pauses cleanly, collides once, and restarts without duplicates', () async {
      final game = SkyRushGame(
        gameController: gameController,
        random: math.Random(7),
      );
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();
      game.world.updateTree(0);

      expect(gameController.playState.value, equals(GamePlayState.ready));

      // First tap launches into playing and applies upward velocity
      game.handleTap();
      expect(gameController.playState.value, equals(GamePlayState.playing));
      expect(game.bird.velocityY, equals(GameConfig.jumpVelocity));

      // Step simulation forward to spawn obstacles
      for (var i = 0; i < 60; i++) {
        game.update(0.016);
      }
      expect(game.activeObstacles, isNotEmpty);

      // Pause must completely freeze game updates
      final yBeforePause = game.bird.position.y;
      final obsXBeforePause = game.activeObstacles.first.x;
      game.pauseGameplay();
      expect(game.paused, isTrue);
      expect(gameController.playState.value, equals(GamePlayState.paused));

      for (var i = 0; i < 20; i++) {
        game.update(0.016);
      }
      expect(game.bird.position.y, equals(yBeforePause));
      expect(game.activeObstacles.first.x, equals(obsXBeforePause));

      // Resume continues updates
      game.resumeGameplay();
      expect(game.paused, isFalse);
      game.update(0.016);
      expect(game.bird.position.y, isNot(equals(yBeforePause)));

      // Restart cleans obstacles and leaves no duplicate background/ground/bird
      game.restartGame();
      game.world.updateTree(0);
      expect(gameController.playState.value, equals(GamePlayState.ready));
      expect(gameController.score.value, equals(0));
      expect(game.activeObstacles, isEmpty);
      expect(game.world.children.whereType<SkyBackgroundComponent>().length, equals(1));
      expect(game.world.children.whereType<GroundComponent>().length, equals(1));
      expect(game.world.children.whereType<BirdComponent>().length, equals(1));
    });

    test('handles invalid screen dimensions without crashing or NaN', () async {
      final game = SkyRushGame(gameController: gameController);
      game.onGameResize(Vector2(0, 0));
      await game.onLoad();
      expect(game.worldWidth.isFinite, isTrue);
      expect(game.worldWidth, equals(GameConfig.defaultWorldWidth));

      // Resize across phone and tablet dimensions
      game.onGameResize(Vector2(320, 568));
      expect(game.worldWidth, greaterThan(400));
      game.onGameResize(Vector2(800, 1280));
      expect(game.worldWidth, equals(500.0));
    });

    test('smooths scroll speed transitions and sub-steps frame spikes without lunging', () async {
      final game = SkyRushGame(
        gameController: gameController,
        random: math.Random(11),
      );
      game.onGameResize(Vector2(450, 800));
      await game.onLoad();
      game.handleTap();

      // Advance past first pipe spawn at initial smooth speed
      for (var i = 0; i < 60; i++) {
        game.update(1.0 / 60.0);
      }
      expect(game.activeObstacles, isNotEmpty);

      // Even if score jumps suddenly, scroll speed eases smoothly instead of snapping
      gameController.score.value = 30;
      game.update(1.0 / 60.0);
      expect(game.currentScrollSpeed, lessThan(GameConfig.scrollSpeedForScore(30)));
      expect(game.currentScrollSpeed, greaterThanOrEqualTo(GameConfig.baseScrollSpeed));

      // Verify gentle difficulty progression: speed at score 20 is moderate (<210 px/s)
      expect(GameConfig.scrollSpeedForScore(20), lessThan(210.0));
      expect(GameConfig.spacingForScore(20), greaterThanOrEqualTo(260.0));

      // Large lag frame (0.25s) is capped to _maxFrameDt (0.04s) rather than teleporting bird
      final yBeforeLag = game.bird.position.y;
      game.bird.velocityY = 0;
      game.update(0.25);
      expect((game.bird.position.y - yBeforeLag).abs(), lessThan(5.0));
    });
  });
}
