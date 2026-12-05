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

/// Object-pooled spawner placing balanced coin trails, arcs, diamonds, and
/// safe gap coins sharing preloaded sprites with zero per-frame allocations.
class CoinSpawner {
  CoinSpawner({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;
  final List<CoinComponent> _activeCoins = [];
  late final UnmodifiableListView<CoinComponent> _activeCoinsView =
      UnmodifiableListView<CoinComponent>(_activeCoins);
  final List<CoinComponent> _pool = [];
  final List<Sprite> _sharedFrames = [];

  double _distanceSinceLastPattern = 0.0;
  final Vector2 _tmpSpawnPos = Vector2.zero();
  static const int _maxPoolSize = 36;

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
    if (_isSafeCoinPosition(_tmpSpawnPos, [obstacle])) {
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
    required List<ObstaclePair> obstacles,
    required void Function(CoinComponent coin) onSpawn,
    required void Function(CoinComponent coin) onCollected,
  }) {
    final baseX = math.max(worldWidth, GameConfig.defaultWorldWidth) + 52.0;
    const minY = 126.0;
    const maxY = GameConfig.playableHeight - 126.0;
    final centerY = minY + _random.nextDouble() * (maxY - minY);

    final patternType = _random.nextInt(5);
    switch (patternType) {
      case 0:
        // Parabolic jump arc
        for (var i = 0; i < 4; i++) {
          final t = i - 1.5;
          _tryPlaceAt(
            baseX + i * 44.0,
            (centerY - 38.0 + t * t * 18.0).clamp(minY, maxY),
            i * 0.55,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      case 1:
        // Straight flight trail
        for (var i = 0; i < 4; i++) {
          _tryPlaceAt(
            baseX + i * 42.0,
            centerY,
            i * 0.5,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      case 2:
        // Sine wave trail
        for (var i = 0; i < 4; i++) {
          _tryPlaceAt(
            baseX + i * 42.0,
            (centerY + math.sin(i * 1.1) * 30.0).clamp(minY, maxY),
            i * 0.55,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      case 3:
        // Diamond formation
        const offsets = [
          Offset(0, 0),
          Offset(38, -28),
          Offset(38, 28),
          Offset(76, 0),
        ];
        for (var i = 0; i < offsets.length; i++) {
          _tryPlaceAt(
            baseX + offsets[i].dx,
            (centerY + offsets[i].dy).clamp(minY, maxY),
            i * 0.6,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
      default:
        // Staircase climb / descent
        final dir = _random.nextBool() ? -1.0 : 1.0;
        for (var i = 0; i < 4; i++) {
          _tryPlaceAt(
            baseX + i * 42.0,
            (centerY + dir * (i - 1.5) * 20.0).clamp(minY, maxY),
            i * 0.5,
            obstacles,
            onSpawn,
            onCollected,
          );
        }
        break;
    }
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
    if (_isSafeCoinPosition(_tmpSpawnPos, obstacles)) {
      _acquireAndAdd(
        position: _tmpSpawnPos,
        bobPhase: bobPhase,
        onSpawn: onSpawn,
        onCollected: onCollected,
      );
    }
  }

  /// Ensures coins never overlap obstacle pipes or caps (including safe padding).
  bool _isSafeCoinPosition(Vector2 pos, List<ObstaclePair> obstacles) {
    const padding = 14.0;
    final safeRadius = GameConfig.coinRadius + padding;
    if (pos.y - safeRadius <= 24.0 ||
        pos.y + safeRadius >= GameConfig.playableHeight - 24.0) {
      return false;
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
  }
}
