import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/constants/game_config.dart';

/// Pooled, animated collectible coin sharing preloaded sprites with zero
/// per-frame allocations and duplicate-pickup guard.
class CoinComponent extends PositionComponent {
  CoinComponent()
      : super(
          size: Vector2.all(GameConfig.coinRadius * 2),
          anchor: Anchor.center,
        );

  List<Sprite> _frames = const [];
  final List<Sprite> _ownedFallbackFrames = [];
  bool _spritesLoaded = false;

  bool collected = false;
  int value = GameConfig.coinValue;
  double _baseY = 0;
  double _bobPhase = 0;
  double _animTimer = 0;
  int _frameIndex = 0;

  void Function(CoinComponent coin)? _onCollected;
  void Function(CoinComponent coin)? _onDespawn;

  static const Offset _glowCenter = Offset(
    GameConfig.coinRadius,
    GameConfig.coinRadius,
  );
  static const double _fallbackRadius = GameConfig.coinRadius * 0.85;

  // Pre-allocated fallback & glow paints
  final Paint _glowPaint = Paint()..color = const Color(0x45FFD54F);
  final Paint _bonusGlowPaint = Paint()..color = const Color(0x66FF8F1F);
  final Paint _fallbackFill = Paint()..color = const Color(0xFFFFCA28);
  final Paint _bonusFallbackFill = Paint()..color = const Color(0xFFFF8F1F);
  final Paint _fallbackBorder = Paint()
    ..color = const Color(0xFF2A1B17)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4;

  void configure({
    required Vector2 position,
    required double bobPhase,
    required void Function(CoinComponent coin) onCollected,
    required void Function(CoinComponent coin) onDespawn,
    int coinValue = GameConfig.coinValue,
    List<Sprite>? sharedFrames,
  }) {
    this.position.setFrom(position);
    value = coinValue;
    _baseY = position.y;
    _bobPhase = bobPhase;
    _onCollected = onCollected;
    _onDespawn = onDespawn;
    collected = false;
    _animTimer = 0;
    if (sharedFrames != null && sharedFrames.isNotEmpty) {
      _frames = sharedFrames;
      _spritesLoaded = true;
    }
    _frameIndex = (bobPhase * 2).floor() % AssetPaths.coinFrames.length;
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    if (_spritesLoaded || _frames.isNotEmpty) return;
    _spritesLoaded = true;
    final game = findGame();
    if (game == null) return;

    for (final path in AssetPaths.coinFrames) {
      try {
        final image = await game.images.load(path);
        _ownedFallbackFrames.add(Sprite(image));
      } catch (_) {}
    }
    if (_ownedFallbackFrames.isNotEmpty) {
      _frames = _ownedFallbackFrames;
    }
  }

  /// Advances coin rotation, vertical bobbing, horizontal scroll, and pickup check.
  void advance({
    required double dt,
    required double scrollSpeed,
    required Offset birdCenter,
    required double birdRadius,
  }) {
    if (collected) return;
    final clampedDt = dt.clamp(0.0, 0.05);

    position.x -= scrollSpeed * clampedDt;
    _bobPhase += clampedDt * 4.2;
    position.y = _baseY + math.sin(_bobPhase) * 5.0;

    _animTimer += clampedDt;
    if (_animTimer >= 0.09) {
      _animTimer -= 0.09;
      _frameIndex = (_frameIndex + 1) % AssetPaths.coinFrames.length;
    }

    // Circle-vs-circle pickup test (squared distance avoids sqrt)
    final dx = position.x - birdCenter.dx;
    final dy = position.y - birdCenter.dy;
    final pickupDist = birdRadius + GameConfig.coinPickupRadius;
    if (dx * dx + dy * dy <= pickupDist * pickupDist) {
      collected = true;
      _onCollected?.call(this);
      return;
    }

    if (position.x + GameConfig.coinRadius < -30.0) {
      _onDespawn?.call(this);
    }
  }

  @override
  void render(Canvas canvas) {
    renderAtCenter(canvas, _glowCenter.dx, _glowCenter.dy);
  }

  /// Renders the coin directly at world coordinates without canvas.save/restore.
  void renderAtWorldPosition(Canvas canvas) {
    renderAtCenter(canvas, position.x, position.y);
  }

  void renderAtCenter(Canvas canvas, double cx, double cy) {
    if (collected) return;

    final isBonus = value > GameConfig.coinValue;
    final scale = isBonus ? 1.16 : 1.0;
    final halfSize = GameConfig.coinRadius * scale;
    final glowRadius =
        GameConfig.coinRadius * (isBonus ? 1.32 : 1.18) *
            (1.0 + math.sin(_bobPhase * 1.5) * 0.10);

    canvas.drawCircle(
      Offset(cx, cy),
      glowRadius,
      isBonus ? _bonusGlowPaint : _glowPaint,
    );

    if (_frames.isNotEmpty) {
      final sprite = _frames[_frameIndex % _frames.length];
      canvas.drawImageRect(
        sprite.image,
        sprite.src,
        Rect.fromLTRB(
          cx - halfSize,
          cy - halfSize,
          cx + halfSize,
          cy + halfSize,
        ),
        sprite.paint,
      );
      return;
    }

    final r = _fallbackRadius * (isBonus ? 1.15 : 1.0);
    final center = Offset(cx, cy);
    canvas.drawCircle(
      center,
      r,
      isBonus ? _bonusFallbackFill : _fallbackFill,
    );
    canvas.drawCircle(
      center,
      r,
      _fallbackBorder,
    );
  }
}
