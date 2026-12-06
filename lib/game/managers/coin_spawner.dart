import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/game/components/coin.dart';
import 'package:sky_rush/game/components/obstacle.dart';
import 'package:sky_rush/game/managers/collision_manager.dart';

/// Object-pooled spawner placing balanced coin trails, arcs, wave paths, and
/// safe gap coins aligned to the player's reachable flight trajectory.
class CoinSpawner {
  CoinSpawner({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;
  final List<CoinComponent> _activeCoins = [];
  late final UnmodifiableListView<CoinComponent> _activeCoinsView =
      UnmodifiableListView<CoinComponent>(_activeCoins);
  final List<CoinComponent> _pool = [];
  final List<Sprite> _sharedFrames = [];

  double _distanceSinceLastPattern = 0.0;
  double? _lastPatternCenterY;
  final Vector2 _tmpSpawnPos = Vector2.zero();
  static const int _maxPoolSize = 36;

  // Vertical safety corridor keeping pattern coins clear of ceiling HUD and ground.
  static const double _minPatternCenterY = 205.0;
  static const double _maxPatternCenterY = GameConfig.playableHeight - 195.0;
  static const double _minSafePatternCoinY = 176.0;
  static const double _maxSafePatternCoinY = GameConfig.playableHeight - 168.0;

  // Gap coins match obstacle gap boundaries safely while clearing ceiling & ground.
  static const double _minSafeGapCoinY = 140.0;
  static const double _maxSafeGapCoinY = GameConfig.playableHeight - 140.0;

  // Trajectory & spacing guards preventing unreachable or overlapping coins.
  static const double _maxTrajectoryOffsetY = 60.0;
  static const double _maxConsecutivePatternDeltaY = 120.0;
  static const double _maxBirdDeviationY = 135.0;
  static const double _minCoinToCoinDistance = GameConfig.coinRadius * 2.25;
  static const double _minPatternGroupBufferX = 95.0;
  static const double _obstacleCorridorWindowX = 110.0;

  /// Zero-allocation read-only view of active coins.
  List<CoinComponent> get activeCoins => _activeCoinsView;

  /// Preloads all coin animation frames once so spawned coins never hitch.
  Future<void> preloadSprites(Images images) async {
    if (_sharedFrames.isNotEmpty) return;
    for (final path in AssetPaths.coinFrames) {
      try {
        _sharedFrames.add(Sprite(await images.load(path)));
      } catch (_) {}
    }
  }

  void update({
    required double dt,
    required double scrollSpeed,
    required double worldWidth,
    required Offset birdCenter,
    required double birdRadius,
    required List<ObstaclePair> obstacles,
    required void Function(CoinComponent coin) onSpawn,
    required void Function(CoinComponent coin) onCollected,
  }) {
    final clampedDt = dt.clamp(0.0, 0.05);

    for (var i = _activeCoins.length - 1; i >= 0; i--) {
      final coin = _activeCoins[i];
      coin.advance(
        dt: clampedDt,
        scrollSpeed: scrollSpeed,
        birdCenter: birdCenter,
        birdRadius: birdRadius,
      );
    }

    _distanceSinceLastPattern += scrollSpeed * clampedDt;

    if (_distanceSinceLastPattern >= GameConfig.coinPatternSpacing) {
      _distanceSinceLastPattern = 0.0;
      if (_random.nextDouble() <= GameConfig.coinSpawnChanceBetweenObstacles) {
        _spawnPattern(
          worldWidth: worldWidth,
          birdCenterY: birdCenter.dy,
          obstacles: obstacles,
          onSpawn: onSpawn,
          onCollected: onCollected,
        );
      }
    }
  }

  /// Spawns a safe coin (or lucky 5x bonus coin) inside an obstacle's center gap.
  void maybeSpawnGapCoin({
    required ObstaclePair obstacle,
    required void Function(CoinComponent coin) onSpawn,
    required void Function(CoinComponent coin) onCollected,
  }) {
    if (_random.nextDouble() > GameConfig.coinGapRewardChance) return;
    _tmpSpawnPos.setValues(obstacle.centerX, obstacle.gapCenterY);
    if (_isSafeCoinPosition(
      _tmpSpawnPos,
      [obstacle],
      minSafeY: _minSafeGapCoinY,
      maxSafeY: _maxSafeGapCoinY,
      enforceCorridorReachability: false,
    )) {
      final isBonus = _random.nextDouble() <= GameConfig.bonusGapCoinChance;
      _acquireAndAdd(
        position: _tmpSpawnPos,
        bobPhase: _random.nextDouble() * math.pi * 2,
        coinValue: isBonus ? GameConfig.bonusGapCoinValue : GameConfig.coinValue,
        onSpawn: onSpawn,
        onCollected: onCollected,
      );
    }
  }

  void _spawnPattern({
    required double worldWidth,
    required double birdCenterY,
    required List<ObstaclePair> obstacles,
    required void Function(CoinComponent coin) onSpawn,
    required void Function(CoinComponent coin) onCollected,
  }) {
    final spawnEdgeX = math.max(worldWidth, GameConfig.defaultWorldWidth);
    final baseX = spawnEdgeX + 44.0;
    const patternSpanX = 92.0;

    // Avoid crowding right next to an already active coin group or gap coin;
    // defer briefly rather than skipping an entire spacing window.
    for (final existing in _activeCoins) {
      if (existing.position.x >= baseX - _minPatternGroupBufferX &&
          existing.position.x <= baseX + patternSpanX + _minPatternGroupBufferX) {
        _distanceSinceLastPattern = GameConfig.coinPatternSpacing * 0.5;
        return;
      }
    }

    final centerY = _resolveTrajectoryCenterY(
      baseX: baseX,
      patternSpanX: patternSpanX,
      birdCenterY: birdCenterY,
      obstacles: obstacles,
    );
    _lastPatternCenterY = centerY;

    final patternType = _random.nextInt(5);
    switch (patternType) {
      case 0:
        // Balanced 3-coin flap arc matching a single upward hop
        const arcOffsets = [10.0, -24.0, 10.0];
        for (var i = 0; i < arcOffsets.length; i++) {
          _tryPlaceAt(
            baseX + i * 44.0,
            (centerY + arcOffsets[i])
                .clamp(_minSafePatternCoinY, _maxSafePatternCoinY),
            i * 0.55,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      case 1:
        // Straight flight cruise trail
        for (var i = 0; i < 3; i++) {
          _tryPlaceAt(
            baseX + i * 46.0,
            centerY.clamp(_minSafePatternCoinY, _maxSafePatternCoinY),
            i * 0.5,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      case 2:
        // Gentle controlled wave within natural flight envelope
        const waveOffsets = [-18.0, 18.0, -14.0];
        for (var i = 0; i < waveOffsets.length; i++) {
          _tryPlaceAt(
            baseX + i * 44.0,
            (centerY + waveOffsets[i])
                .clamp(_minSafePatternCoinY, _maxSafePatternCoinY),
            i * 0.55,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      case 3:
        // Glide-dip curve rewarding drop-then-flap timing
        const dipOffsets = [-16.0, 20.0, -16.0];
        for (var i = 0; i < dipOffsets.length; i++) {
          _tryPlaceAt(
            baseX + i * 44.0,
            (centerY + dipOffsets[i])
                .clamp(_minSafePatternCoinY, _maxSafePatternCoinY),
            i * 0.6,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      default:
        // Controlled ascending / descending flight staircase
        final dir = _random.nextBool() ? -1.0 : 1.0;
        for (var i = 0; i < 3; i++) {
          _tryPlaceAt(
            baseX + i * 44.0,
            (centerY + dir * (i - 1) * 24.0)
                .clamp(_minSafePatternCoinY, _maxSafePatternCoinY),
            i * 0.5,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
    }
  }

  /// Derives a reachable vertical center aligned to obstacle gaps and player altitude.
  double _resolveTrajectoryCenterY({
    required double baseX,
    required double patternSpanX,
    required double birdCenterY,
    required List<ObstaclePair> obstacles,
  }) {
    final safeBirdY = birdCenterY.isFinite
        ? birdCenterY.clamp(_minPatternCenterY, _maxPatternCenterY)
        : GameConfig.playableHeight * GameConfig.birdStartYRatio;

    ObstaclePair? corridorObstacle;
    ObstaclePair? rightmostObstacle;
    var bestCorridorDist = double.infinity;
    final midX = baseX + patternSpanX * 0.5;

    for (final obs in obstacles) {
      if (rightmostObstacle == null || obs.centerX > rightmostObstacle.centerX) {
        rightmostObstacle = obs;
      }
      final overlapsWindow =
          obs.x - _obstacleCorridorWindowX <= baseX + patternSpanX &&
              obs.x + GameConfig.obstacleCapWidth + _obstacleCorridorWindowX >=
                  baseX;
      if (overlapsWindow) {
        final dist = (obs.centerX - midX).abs();
        if (dist < bestCorridorDist) {
          bestCorridorDist = dist;
          corridorObstacle = obs;
        }
      }
    }

    // Near an obstacle: stay closely aligned to that obstacle's safe gap path.
    if (corridorObstacle != null) {
      final maxJitter = math.min(28.0, corridorObstacle.gapHeight * 0.18);
      final jitter = (_random.nextDouble() * 2.0 - 1.0) * maxJitter;
      return (corridorObstacle.gapCenterY + jitter)
          .clamp(_minPatternCenterY, _maxPatternCenterY);
    }

    // In open air: blend active obstacle lane with bird flight trajectory.
    final anchorY = rightmostObstacle != null
        ? rightmostObstacle.gapCenterY * 0.65 + safeBirdY * 0.35
        : safeBirdY;

    var candidateY =
        anchorY + (_random.nextDouble() * 2.0 - 1.0) * _maxTrajectoryOffsetY;

    // Limit extreme vertical jumps relative to player trajectory, obstacle lane, and prior group.
    candidateY = candidateY.clamp(
      safeBirdY - _maxBirdDeviationY,
      safeBirdY + _maxBirdDeviationY,
    );
    if (rightmostObstacle != null) {
      candidateY = candidateY.clamp(
        rightmostObstacle.gapCenterY - 110.0,
        rightmostObstacle.gapCenterY + 110.0,
      );
    }
    if (_lastPatternCenterY != null) {
      candidateY = candidateY.clamp(
        _lastPatternCenterY! - _maxConsecutivePatternDeltaY,
        _lastPatternCenterY! + _maxConsecutivePatternDeltaY,
      );
    }

    return candidateY.clamp(_minPatternCenterY, _maxPatternCenterY);
  }

  void _tryPlaceAt(
    double x,
    double y,
    double bobPhase,
    List<ObstaclePair> obstacles,
    void Function(CoinComponent coin) onSpawn,
    void Function(CoinComponent coin) onCollected,
  ) {
    _tmpSpawnPos.setValues(x, y);
    if (_isSafeCoinPosition(
      _tmpSpawnPos,
      obstacles,
      minSafeY: _minSafePatternCoinY,
      maxSafeY: _maxSafePatternCoinY,
      enforceCorridorReachability: true,
    )) {
      _acquireAndAdd(
        position: _tmpSpawnPos,
        bobPhase: bobPhase,
        onSpawn: onSpawn,
        onCollected: onCollected,
      );
    }
  }

  /// Ensures coins stay inside safe bounds, clear obstacles/corridors, and never overlap.
  bool _isSafeCoinPosition(
    Vector2 pos,
    List<ObstaclePair> obstacles, {
    required double minSafeY,
    required double maxSafeY,
    required bool enforceCorridorReachability,
  }) {
    if (pos.x < 0.0 || !pos.x.isFinite || !pos.y.isFinite) {
      return false;
    }

    const padding = 16.0;
    final safeRadius = GameConfig.coinRadius + padding;
    if (pos.y < minSafeY || pos.y > maxSafeY) {
      return false;
    }

    // Prevent spawning on top of an already active coin (including gap coins).
    const minDistSq = _minCoinToCoinDistance * _minCoinToCoinDistance;
    for (final existing in _activeCoins) {
      final dx = existing.position.x - pos.x;
      final dy = existing.position.y - pos.y;
      if (dx * dx + dy * dy < minDistSq) {
        return false;
      }
    }

    final center = Offset(pos.x, pos.y);
    for (final obs in obstacles) {
      if (CollisionManager.circleIntersectsRect(
              center, safeRadius, obs.topBodyRect) ||
          CollisionManager.circleIntersectsRect(
              center, safeRadius, obs.topCapRect) ||
          CollisionManager.circleIntersectsRect(
              center, safeRadius, obs.bottomCapRect) ||
          CollisionManager.circleIntersectsRect(
              center, safeRadius, obs.bottomBodyRect)) {
        return false;
      }

      // Reject bait coins directly beside an obstacle yet outside its passable gap.
      if (enforceCorridorReachability &&
          pos.x >= obs.x - _obstacleCorridorWindowX &&
          pos.x <= obs.x + GameConfig.obstacleCapWidth + _obstacleCorridorWindowX) {
        final safeGapTop = obs.gapTop + GameConfig.coinRadius + 14.0;
        final safeGapBottom = obs.gapBottom - GameConfig.coinRadius - 14.0;
        if (pos.y < safeGapTop || pos.y > safeGapBottom) {
          return false;
        }
      }
    }
    return true;
  }

  void _acquireAndAdd({
    required Vector2 position,
    required double bobPhase,
    int coinValue = GameConfig.coinValue,
    required void Function(CoinComponent coin) onSpawn,
    required void Function(CoinComponent coin) onCollected,
  }) {
    final coin = _pool.isNotEmpty ? _pool.removeLast() : CoinComponent();
    coin.configure(
      position: position,
      bobPhase: bobPhase,
      coinValue: coinValue,
      sharedFrames: _sharedFrames,
      onCollected: (c) {
        _release(c);
        onCollected(c);
      },
      onDespawn: _release,
    );
    _activeCoins.add(coin);
    onSpawn(coin);
  }

  void _release(CoinComponent coin) {
    coin.collected = true;
    _activeCoins.remove(coin);
    if (_pool.length < _maxPoolSize && !_pool.contains(coin)) {
      _pool.add(coin);
    }
  }

  void clear() {
    for (var i = _activeCoins.length - 1; i >= 0; i--) {
      _release(_activeCoins[i]);
    }
    _activeCoins.clear();
    _distanceSinceLastPattern = 0.0;
    _lastPatternCenterY = null;
  }
}
