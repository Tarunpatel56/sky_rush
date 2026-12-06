import 'dart:math' as math;

/// Physics, world dimensions, obstacle tuning, and progressive difficulty curve.
///
/// All gameplay measurements operate in a normalized virtual height of
/// [worldHeight] (`800.0`) logical units so physics behave identically across
/// all Android phone and tablet aspect ratios without black letterboxing.
class GameConfig {
  GameConfig._();

  // Virtual world baseline
  static const double worldHeight = 800.0;
  static const double defaultWorldWidth = 450.0;
  static const double groundHeight = 112.0;
  static const double playableHeight = worldHeight - groundHeight;

  // Bird physical & visual parameters
  static const double birdWidth = 54.0;
  static const double birdHeight = 45.0;
  static const double birdHitRadius = 16.5;
  static const double birdStartYRatio = 0.44;
  static const double birdMinX = 88.0;
  static const double birdMaxX = 180.0;
  static const double birdXRatio = 0.28;

  // Bird flight physics
  static const double gravity = 1340.0;
  static const double jumpVelocity = -445.0;
  static const double maxFallSpeed = 520.0;
  static const double maxTiltUpRad = -0.45;
  static const double maxTiltDownRad = 1.15;
  static const double wingFrameStepTime = 0.085;

  // Obstacles & fair difficulty progression
  static const double obstacleWidth = 68.0;
  static const double obstacleCapWidth = 78.0;
  static const double obstacleCapHeight = 25.0;
  static const double minTopPipeHeight = 72.0;
  static const double minBottomPipeHeight = 72.0;

  static const double baseScrollSpeed = 165.0;
  static const double maxScrollSpeed = 248.0;
  static const double speedIncrementPerPoint = 0.92;
  static const double speedLerpRate = 2.4;

  static const double baseGapHeight = 186.0;
  static const double minGapHeight = 148.0;
  static const double gapShrinkPerPoint = 0.45;

  static const double baseObstacleSpacing = 278.0;
  static const double minObstacleSpacing = 238.0;
  static const double spacingShrinkPerPoint = 0.45;

  /// Maximum vertical jump between consecutive gap centers so every
  /// obstacle sequence remains physically traversable.
  static const double maxConsecutiveGapDelta = 190.0;

  // Coin spawning & reward economy tuning (configurable)
  static const double coinRadius = 17.0;
  static const double coinPickupRadius = 22.0;
  static const int coinValue = 1;
  static const double coinPatternSpacing = 310.0;
  static const double coinSpawnChanceBetweenObstacles = 0.84;
  static const double coinGapRewardChance = 0.55;
  static const double bonusGapCoinChance = 0.25;
  static const int bonusGapCoinValue = 5;
  static const int streakBonusInterval = 10;
  static const int streakBonusCoins = 15;
  static const int rewardedBonusCoins = 50;
  static const int maxInterstitialFreeRunsBetweenAds = 3;
  static const int interstitialMinCooldownSeconds = 90;
  static const int rewardedMenuCooldownSeconds = 20;

  /// Returns the current horizontal scroll speed for [score].
  static double scrollSpeedForScore(int score) {
    final s = math.max(0, score);
    return math.min(maxScrollSpeed, baseScrollSpeed + s * speedIncrementPerPoint);
  }

  /// Returns the obstacle gap height for [score], clamped to [minGapHeight].
  static double gapHeightForScore(int score) {
    final s = math.max(0, score);
    return math.max(minGapHeight, baseGapHeight - s * gapShrinkPerPoint);
  }

  /// Returns the horizontal distance between consecutive obstacles for [score].
  static double spacingForScore(int score) {
    final s = math.max(0, score);
    return math.max(
      minObstacleSpacing,
      baseObstacleSpacing - s * spacingShrinkPerPoint,
    );
  }

  /// Computes a safe clamped bird X coordinate for a given [worldWidth].
  static double birdXForWorldWidth(double worldWidth) {
    if (worldWidth <= 0) return defaultWorldWidth * birdXRatio;
    return (worldWidth * birdXRatio).clamp(birdMinX, birdMaxX);
  }
}
