import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/game/components/background.dart';
import 'package:sky_rush/game/components/bird.dart';
import 'package:sky_rush/game/components/coin.dart';
import 'package:sky_rush/game/components/ground.dart';
import 'package:sky_rush/game/components/obstacle.dart';
import 'package:sky_rush/game/components/particle_effects.dart';
import 'package:sky_rush/game/components/score_component.dart';
import 'package:sky_rush/game/components/weather_layer.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_spawner.dart';
import 'package:sky_rush/game/managers/collision_manager.dart';
import 'package:sky_rush/game/managers/obstacle_manager.dart';

/// Core Flame 2D engine powering Sky Rush physics, pooled obstacles/coins,
/// pooled particle/score layers, skins, collisions, and revive/restart.
class SkyRushGame extends FlameGame with TapCallbacks {
  SkyRushGame({
    required this.gameController,
    this.skinManager,
    this.onGameOverSettled,
    bool dynamicDayNightEnabled = true,
    bool weatherEffectsEnabled = true,
    math.Random? random,
  })  : _isDynamicDayNight = dynamicDayNightEnabled,
        _isWeatherEffects = weatherEffectsEnabled,
        _obstacleManager = ObstacleManager(random: random),
        _coinSpawner = CoinSpawner(random: random),
        _collisionManager = const CollisionManager();

  final GameController gameController;
  final BirdSkinManager? skinManager;
  final VoidCallback? onGameOverSettled;
  final ObstacleManager _obstacleManager;
  final CoinSpawner _coinSpawner;
  final CollisionManager _collisionManager;

  bool _isDynamicDayNight;
  bool _isWeatherEffects;

  late SkyBackgroundComponent _background;
  late WeatherLayer _weatherLayer;
  late GroundComponent _ground;
  late BirdComponent _bird;
  late final _PooledObstacleLayer _obstacleLayer =
      _PooledObstacleLayer(_obstacleManager);
  late final _PooledCoinLayer _coinLayer = _PooledCoinLayer(_coinSpawner);
  final PooledParticleLayer _particleLayer = PooledParticleLayer();
  final PooledScorePopupLayer _scorePopupLayer = PooledScorePopupLayer();

  double _worldWidth = GameConfig.defaultWorldWidth;
  double _currentScrollSpeed = GameConfig.baseScrollSpeed;
  double _smoothedDt = 1.0 / 60.0;
  bool _collisionHandled = false;
  double _shakeTimeRemaining = 0.0;
  double _activePlayAccumulator = 0.0;
  final math.Random _shakeRandom = math.Random();
  final Vector2 _shakeOffset = Vector2.zero();

  static const double _maxFrameDt = 0.04;

  bool _worldReady = true;
  bool _componentsReady = false;
  bool _gameOverSettled = false;
  bool _disposed = false;

  double get worldWidth => _worldWidth;
  double get currentScrollSpeed => _currentScrollSpeed;
  BirdComponent get bird => _bird;
  SkyBackgroundComponent get background => _background;
  WeatherLayer get weatherLayer => _weatherLayer;
  List<ObstaclePair> get activeObstacles => _obstacleManager.activeObstacles;
  List<CoinComponent> get activeCoins => _coinSpawner.activeCoins;
  bool get hasSettledGameOver => _gameOverSettled;

  /// Updates the Dynamic Day/Night backdrop cycle preference live.
  void setDynamicDayNightEnabled(bool enabled) {
    _isDynamicDayNight = enabled;
    if (!_disposed && (_componentsReady || isLoaded)) {
      _background.setDynamicEnabled(enabled);
    }
  }

  /// Updates the atmospheric weather particle preference live.
  void setWeatherEffectsEnabled(bool enabled) {
    _isWeatherEffects = enabled;
    if (!_disposed && (_componentsReady || isLoaded)) {
      _weatherLayer.setEnabled(enabled);
    }
  }

  void trimMemory() {
    if (!_disposed && isLoaded) {
      _bird.trimUnusedCache();
    }
  }

  void releaseCachedTextures() {
    if (isLoaded) {
      _bird.clearAllCache();
    }
    images.clearCache();
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    camera.viewfinder.anchor = Anchor.topLeft;
    camera.viewfinder.position = Vector2.zero();
    _syncViewportScale(size);

    _background = SkyBackgroundComponent(
      worldWidth: _worldWidth,
      dynamicEnabled: _isDynamicDayNight,
    );
    _weatherLayer = WeatherLayer(
      worldWidth: _worldWidth,
      enabled: _isWeatherEffects,
    );
    _ground = GroundComponent(worldWidth: _worldWidth);
    _bird = BirdComponent(
      startX: GameConfig.birdXForWorldWidth(_worldWidth),
      initialSkin: skinManager?.selectedSkin,
    );

    _background.priority = 0;
    _weatherLayer.priority = 1;
    _obstacleLayer.priority = 2;
    _coinLayer.priority = 3;
    _ground.priority = 5;
    _bird.priority = 6;
    _particleLayer.priority = 7;
    _scorePopupLayer.priority = 8;

    await Future.wait([
      _obstacleManager.preloadSprites(images),
      _coinSpawner.preloadSprites(images),
    ]);

    await world.add(_background);
    await world.add(_weatherLayer);
    await world.add(_obstacleLayer);
    await world.add(_coinLayer);
    await world.add(_ground);
    await world.add(_bird);
    await world.add(_particleLayer);
    await world.add(_scorePopupLayer);

    _componentsReady = true;
    gameController.prepareNewRun();
  }

  /// Syncs bird appearance whenever player changes skins in the Bird Shop.
  Future<void> refreshEquippedSkin() async {
    if (_disposed || !isLoaded) return;
    final skin = skinManager?.selectedSkin;
    if (skin != null) {
      await _bird.applySkin(skin);
    }
  }

  @override
  void onDispose() {
    if (_disposed) return;
    _disposed = true;
    _componentsReady = false;
    pauseEngine();
    _obstacleManager.clear();
    _coinSpawner.clear();
    _particleLayer.clear();
    _scorePopupLayer.clear();
    _weatherLayer.setMotion(
      scrollSpeed: GameConfig.baseScrollSpeed,
      frozen: false,
    );
    if (isLoaded) {
      _bird.clearAllCache();
      world.removeAll(world.children);
      processLifecycleEvents();
    }
    images.clearCache();
    assets.clearCache();
    super.onDispose();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _syncViewportScale(size);
    if (isLoaded) {
      _background.updateWorldWidth(_worldWidth);
      _weatherLayer.updateWorldWidth(_worldWidth);
      _ground.updateWorldWidth(_worldWidth);
      _bird.updateX(GameConfig.birdXForWorldWidth(_worldWidth));
    }
  }

  void _syncViewportScale(Vector2 canvasSize) {
    if (canvasSize.x <= 0 ||
        canvasSize.y <= 0 ||
        !canvasSize.x.isFinite ||
        !canvasSize.y.isFinite) {
      _worldWidth = GameConfig.defaultWorldWidth;
      camera.viewfinder.zoom = 1.0;
      return;
    }

    final zoom = canvasSize.y / GameConfig.worldHeight;
    camera.viewfinder.zoom = zoom;
    _worldWidth = (canvasSize.x / zoom).clamp(320.0, 1400.0);
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    handleTap();
  }

  void handleTap() {
    final state = gameController.playState.value;
    if (state == GamePlayState.paused || state == GamePlayState.gameOver) {
      return;
    }

    if (state == GamePlayState.ready) {
      gameController.startPlaying();
    }

    _bird.flap();
    gameController.onBirdFlap();

    if (isLoaded) {
      _particleLayer.emitFlapBurst(
        _bird.position.x,
        _bird.position.y,
        trailStyle: _bird.skin.trailStyle,
      );
    }
  }

  void pauseGameplay() {
    if (gameController.playState.value != GamePlayState.playing) return;
    gameController.pauseGame();
    paused = true;
  }

  void resumeGameplay() {
    if (gameController.playState.value != GamePlayState.paused) return;
    paused = false;
    gameController.resumeGame();
  }

  /// Revives the bird cleanly mid-run after a verified Rewarded Ad watch.
  void reviveAfterAd() {
    if (gameController.playState.value != GamePlayState.gameOver ||
        gameController.hasRevivedThisRun.value) {
      return;
    }

    paused = false;
    _worldReady = true;
    _collisionHandled = false;
    _gameOverSettled = false;
    _shakeTimeRemaining = 0.0;
    camera.viewfinder.position = Vector2.zero();

    final list = _obstacleManager.activeObstacles;
    for (var i = list.length - 1; i >= 0; i--) {
      final obs = list[i];
      if ((obs.centerX - _bird.position.x).abs() < 165.0) {
        _obstacleManager.releaseObstacle(obs);
      }
    }

    _bird.revive();
    if (isLoaded) {
      _particleLayer.emitReviveBurst(_bird.position.x, _bird.position.y);
    }
    gameController.onReviveUsed();
  }

  void restartGame() {
    paused = false;
    _worldReady = true;
    _collisionHandled = false;
    _gameOverSettled = false;
    _shakeTimeRemaining = 0.0;
    _activePlayAccumulator = 0.0;
    camera.viewfinder.position = Vector2.zero();

    _obstacleManager.clear();
    _coinSpawner.clear();
    _particleLayer.clear();
    _scorePopupLayer.clear();
    _weatherLayer.setMotion(
      scrollSpeed: GameConfig.baseScrollSpeed,
      frozen: false,
    );

    _currentScrollSpeed = GameConfig.baseScrollSpeed;
    _smoothedDt = 1.0 / 60.0;
    _ground.reset();
    _bird.reset(GameConfig.birdXForWorldWidth(_worldWidth));
    unawaited(refreshEquippedSkin());
    _background.setMotion(
      scrollSpeed: _currentScrollSpeed,
      frozen: false,
    );
    _ground.setMotion(
      scrollSpeed: _currentScrollSpeed,
      frozen: false,
    );

    gameController.prepareNewRun();
  }

  @override
  void update(double dt) {
    if (gameController.playState.value == GamePlayState.paused) {
      return;
    }

    final frameDt = dt.clamp(0.0, _maxFrameDt);
    final state = gameController.playState.value;

    if (state == GamePlayState.ready) {
      _currentScrollSpeed = GameConfig.baseScrollSpeed;
    _smoothedDt = 1.0 / 60.0;
      _background.setMotion(
        scrollSpeed: GameConfig.baseScrollSpeed * 0.75,
        frozen: false,
      );
      _weatherLayer.setMotion(
        scrollSpeed: GameConfig.baseScrollSpeed * 0.75,
        frozen: false,
      );
      _ground.setMotion(
        scrollSpeed: GameConfig.baseScrollSpeed,
        frozen: false,
      );
      super.update(frameDt);
      _bird.updateReadyHover(frameDt);
      return;
    }

    if (state == GamePlayState.gameOver) {
      if (_worldReady) {
        _worldReady = false;
        _background.setMotion(scrollSpeed: 0, frozen: true);
        _weatherLayer.setMotion(scrollSpeed: 0, frozen: true);
        _ground.setMotion(scrollSpeed: 0, frozen: true);
      }
      super.update(frameDt);
      if (_shakeTimeRemaining > 0) {
        _shakeTimeRemaining = math.max(0.0, _shakeTimeRemaining - frameDt);
        if (_shakeTimeRemaining > 0) {
          final amp = 7.0 * (_shakeTimeRemaining / 0.25);
          _shakeOffset.setValues(
            (_shakeRandom.nextDouble() - 0.5) * amp * 2,
            (_shakeRandom.nextDouble() - 0.5) * amp * 2,
          );
          camera.viewfinder.position = _shakeOffset;
        } else {
          camera.viewfinder.position = Vector2.zero();
        }
      }
      if (!_gameOverSettled &&
          _shakeTimeRemaining <= 0 &&
          !_particleLayer.hasActiveParticles &&
          !_scorePopupLayer.hasActivePopups) {
        _gameOverSettled = true;
        onGameOverSettled?.call();
      }
      return;
    }

    if (frameDt <= 0.0) {
      super.update(0.0);
      return;
    }

    // Damp minor Choreographer vsync delta jitter so scrolling stays fluid while passing spikes.
    if ((frameDt - _smoothedDt).abs() < _smoothedDt * 0.40) {
      _smoothedDt = _smoothedDt * 0.65 + frameDt * 0.35;
    } else {
      _smoothedDt = frameDt;
    }
    final stepDt = _smoothedDt;

    // Smoothly ease horizontal world speed toward score target so difficulty never snaps abruptly.
    final targetSpeed =
        GameConfig.scrollSpeedForScore(gameController.score.value);
    final easeFactor = (stepDt * GameConfig.speedLerpRate).clamp(0.0, 1.0);
    _currentScrollSpeed += (targetSpeed - _currentScrollSpeed) * easeFactor;

    _background.setMotion(scrollSpeed: _currentScrollSpeed, frozen: false);
    _weatherLayer.setMotion(scrollSpeed: _currentScrollSpeed, frozen: false);
    _ground.setMotion(scrollSpeed: _currentScrollSpeed, frozen: false);

    // Single lean physics pass per frame eliminates CPU doubling on slower devices.
    _stepActivePhysics(stepDt);
  }

  void _stepActivePhysics(double dt) {
    super.update(dt);

    _activePlayAccumulator += dt;
    if (_activePlayAccumulator >= 1.0) {
      final wholeSeconds = _activePlayAccumulator.floor();
      _activePlayAccumulator -= wholeSeconds;
      gameController.recordPlaySeconds(wholeSeconds);
    }

    _bird.updateFlight(dt);

    _obstacleManager.update(
      dt: dt,
      score: gameController.score.value,
      worldWidth: _worldWidth,
      birdCenterX: _bird.position.x,
      onSpawn: _mountObstacle,
      onPassed: _handleObstaclePassed,
      overrideScrollSpeed: _currentScrollSpeed,
    );

    _coinSpawner.update(
      dt: dt,
      scrollSpeed: _currentScrollSpeed,
      worldWidth: _worldWidth,
      birdCenter: Offset(_bird.position.x, _bird.position.y),
      birdRadius: GameConfig.birdHitRadius,
      obstacles: _obstacleManager.activeObstacles,
      obstacleSpacing: GameConfig.spacingForScore(gameController.score.value),
      onSpawn: _mountCoin,
      onCollected: _handleCoinCollected,
    );

    if (!_collisionHandled) {
      final obstacleList = _bird.isInvulnerable
          ? const <ObstaclePair>[]
          : _obstacleManager.activeObstacles;
      final hit = _collisionManager.checkCollision(
        birdCenter: Offset(_bird.position.x, _bird.position.y),
        birdRadius: GameConfig.birdHitRadius,
        obstacles: obstacleList,
      );
      if (hit) {
        _handleCollision();
      }
    }
  }

  void _mountObstacle(ObstaclePair pair) {
    _coinSpawner.maybeSpawnGapCoin(
      obstacle: pair,
      onSpawn: _mountCoin,
      onCollected: _handleCoinCollected,
    );
  }

  void _mountCoin(CoinComponent coin) {
    // Active coins render inside persistent `_coinLayer` with zero world tree churn.
  }

  void _handleCoinCollected(CoinComponent coin) {
    if (gameController.playState.value != GamePlayState.playing) return;
    unawaited(gameController.onCoinCollected(value: coin.value));
    if (isLoaded) {
      _particleLayer.emitCoinPickupBurst(coin.position.x, coin.position.y);
      _scorePopupLayer.spawn(
        x: coin.position.x,
        y: coin.position.y - 14.0,
        label: '+${coin.value}',
        isRecord: true,
      );
    }
  }

  void _handleObstaclePassed(ObstaclePair pair) {
    if (_collisionHandled ||
        gameController.playState.value != GamePlayState.playing) {
      return;
    }

    final previousBest = gameController.bestScoreBeforeRun.value;
    gameController.incrementScore();
    final newScore = gameController.score.value;
    final brokeRecordNow =
        newScore > previousBest && newScore == previousBest + 1 && previousBest > 0;
    final hitStreakBonus =
        newScore > 0 && newScore % GameConfig.streakBonusInterval == 0;

    if (isLoaded) {
      _scorePopupLayer.spawn(
        x: _bird.position.x + 12.0,
        y: _bird.position.y - 36.0,
        label: brokeRecordNow
            ? 'NEW BEST!'
            : (hitStreakBonus ? '+${GameConfig.streakBonusCoins} BONUS!' : '+1'),
        isRecord: brokeRecordNow || hitStreakBonus,
      );
      _particleLayer.emitScoreSparkle(
        pair.centerX,
        pair.gapCenterY,
        celebratory: brokeRecordNow || hitStreakBonus,
      );
    }
  }

  void _handleCollision() {
    if (_collisionHandled) return;
    _collisionHandled = true;
    _gameOverSettled = false;
    _shakeTimeRemaining = 0.25;

    _bird.markHit();
    final maxCenterY = GameConfig.playableHeight - GameConfig.birdHitRadius;
    if (_bird.position.y > maxCenterY) {
      _bird.position.y = maxCenterY;
    }
    if (_bird.position.y < GameConfig.birdHitRadius) {
      _bird.position.y = GameConfig.birdHitRadius;
    }

    if (isLoaded) {
      _particleLayer.emitCollisionBurst(_bird.position.x, _bird.position.y);
    }

    unawaited(gameController.triggerGameOver());
  }
}

/// Persistent Flame world layer rendering pooled obstacles with zero mount/unmount churn.
class _PooledObstacleLayer extends Component {
  _PooledObstacleLayer(this._manager);

  final ObstacleManager _manager;

  @override
  void render(Canvas canvas) {
    final obstacles = _manager.activeObstacles;
    for (var i = 0; i < obstacles.length; i++) {
      obstacles[i].render(canvas);
    }
  }
}

/// Persistent Flame world layer rendering pooled coins at world coordinates
/// without per-coin canvas.save()/restore().
class _PooledCoinLayer extends Component {
  _PooledCoinLayer(this._spawner);

  final CoinSpawner _spawner;

  @override
  void render(Canvas canvas) {
    final coins = _spawner.activeCoins;
    for (var i = 0; i < coins.length; i++) {
      final coin = coins[i];
      if (!coin.collected) {
        coin.renderAtWorldPosition(canvas);
      }
    }
  }
}
