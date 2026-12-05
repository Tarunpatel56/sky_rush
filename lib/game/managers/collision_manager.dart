import 'dart:ui';

import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/game/components/obstacle.dart';

/// Stateless collision engine evaluating bird hitbox against obstacles,
/// ground, and screen boundaries.
class CollisionManager {
  const CollisionManager();

  /// Checks whether the circular bird hitbox overlaps any hazard.
  bool checkCollision({
    required Offset birdCenter,
    required double birdRadius,
    required Iterable<ObstaclePair> obstacles,
  }) {
    // 1. Screen top ceiling boundary
    if (birdCenter.dy - birdRadius <= 0.0) {
      return true;
    }

    // 2. Ground boundary
    if (birdCenter.dy + birdRadius >= GameConfig.playableHeight) {
      return true;
    }

    // 3. Upper & lower obstacle body and cap rectangles
    for (final obstacle in obstacles) {
      if (circleIntersectsRect(birdCenter, birdRadius, obstacle.topCapRect) ||
          circleIntersectsRect(birdCenter, birdRadius, obstacle.topBodyRect) ||
          circleIntersectsRect(birdCenter, birdRadius, obstacle.bottomCapRect) ||
          circleIntersectsRect(
            birdCenter,
            birdRadius,
            obstacle.bottomBodyRect,
          )) {
        return true;
      }
    }

    return false;
  }

  /// Exact circle-vs-axis-aligned-rectangle intersection test.
  static bool circleIntersectsRect(
    Offset circleCenter,
    double radius,
    Rect rect,
  ) {
    if (rect.width <= 0 || rect.height <= 0) return false;
    final closestX = circleCenter.dx.clamp(rect.left, rect.right);
    final closestY = circleCenter.dy.clamp(rect.top, rect.bottom);
    final dx = circleCenter.dx - closestX;
    final dy = circleCenter.dy - closestY;
    return (dx * dx + dy * dy) <= (radius * radius);
  }
}
