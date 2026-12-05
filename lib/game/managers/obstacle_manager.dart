import 'dart:collection';
import 'dart:math' as math;

import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/game/components/obstacle.dart';

/// Object-pooled manager dynamically spawning and advancing fair obstacles.
class ObstacleManager {
  ObstacleManager({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;
  final List<ObstaclePair> _activeObstacles = [];
  late final UnmodifiableListView<ObstaclePair> _activeObstaclesView =
      UnmodifiableListView<ObstaclePair>(_activeObstacles);
  final List<ObstaclePair> _pool = [];

  static const int _maxPoolSize = 10;

  Sprite? _sharedBodySprite;
  Sprite? _sharedCapSprite;

  double? _lastGapCenterY;
  double _distanceTraveledSinceLast = 0.0;

  /// Zero-allocation read-only view of active obstacles.
  List<ObstaclePair> get activeObstacles => _activeObstaclesView;

  /// Preloads pipe textures once upfront so mid-run spawns cause zero hitches.
  Future<void> preloadSprites(Images images) async {
    try {
      _sharedBodySprite ??= Sprite(await images.load(AssetPaths.pipeBody));
    } catch (_) {}
    try {
      _sharedCapSprite ??= Sprite(await images.load(AssetPaths.pipeCap));
    } catch (_) {}
  }

  /// Updates all active obstacles and spawns new ones from pool smoothly.
  void update({
    required double dt,
    required int score,
    required double worldWidth,
    required double birdCenterX,
    required void Function(ObstaclePair pair) onSpawn,
    required void Function(ObstaclePair pair) onPassed,
    double? overrideScrollSpeed,
  }) {
    final clampedDt = dt.clamp(0.0, 0.05);
    final speed = overrideScrollSpeed ?? GameConfig.scrollSpeedForScore(score);
    final spacing = GameConfig.spacingForScore(score);
    final gapHeight = GameConfig.gapHeightForScore(score);

    for (var i = _activeObstacles.length - 1; i >= 0; i--) {
      final pair = _activeObstacles[i];
      pair.advance(
        dt: clampedDt,
        scrollSpeed: speed,
        birdCenterX: birdCenterX,
      );
      if (pair.isRemoved && i < _activeObstacles.length && _activeObstacles[i] == pair) {
        _activeObstacles.removeAt(i);
        pair.isPooledInactive = true;
        if (_pool.length < _maxPoolSize) {
          _pool.add(pair);
        }
      }
    }

    _distanceTraveledSinceLast += speed * clampedDt;

    final shouldSpawnFirst =
        _activeObstacles.isEmpty && _distanceTraveledSinceLast >= 110.0;
    final shouldSpawnNext =
        _activeObstacles.isNotEmpty && _distanceTraveledSinceLast >= spacing;

    if (shouldSpawnFirst || shouldSpawnNext) {
      _distanceTraveledSinceLast = 0.0;
      final gapCenterY = nextFairGapCenterY(
        gapHeight: gapHeight,
        previousGapCenterY: _lastGapCenterY,
        random: _random,
      );
      _lastGapCenterY = gapCenterY;

      final spawnX = math.max(worldWidth, GameConfig.defaultWorldWidth) + 28.0;
      final pair = _pool.isNotEmpty ? _pool.removeLast() : ObstaclePair.pooled();
      pair.configure(
        startX: spawnX,
        gapCenterY: gapCenterY,
        gapHeight: gapHeight,
        onPassed: onPassed,
        onDespawn: releaseObstacle,
        bodySprite: _sharedBodySprite,
        capSprite: _sharedCapSprite,
      );
      _activeObstacles.add(pair);
      onSpawn(pair);
    }
  }

  /// Releases an obstacle back into the pool cleanly (used on despawn & revive).
  void releaseObstacle(ObstaclePair pair) {
    pair.isPooledInactive = true;
    _activeObstacles.remove(pair);
    if (_pool.length < _maxPoolSize && !_pool.contains(pair)) {
      _pool.add(pair);
    }
  }

  /// Computes a reachable, fair gap center Y avoiding impossible transitions.
  static double nextFairGapCenterY({
    required double gapHeight,
    required math.Random random,
    double? previousGapCenterY,
  }) {
    final minY = GameConfig.minTopPipeHeight + gapHeight * 0.5;
    final maxY = GameConfig.playableHeight -
        GameConfig.minBottomPipeHeight -
        gapHeight * 0.5;

    var low = minY;
    var high = maxY;

    if (previousGapCenterY != null && previousGapCenterY.isFinite) {
      low = math.max(
        minY,
        previousGapCenterY - GameConfig.maxConsecutiveGapDelta,
      );
      high = math.min(
        maxY,
        previousGapCenterY + GameConfig.maxConsecutiveGapDelta,
      );
      if (low > high) {
        low = minY;
        high = maxY;
      }
    }

    return low + random.nextDouble() * (high - low);
  }

  /// Removes all tracked obstacles back to pool and resets generator state cleanly.
  void clear() {
    for (var i = _activeObstacles.length - 1; i >= 0; i--) {
      releaseObstacle(_activeObstacles[i]);
    }
    _activeObstacles.clear();
    _lastGapCenterY = null;
    _distanceTraveledSinceLast = 0.0;
  }
}
