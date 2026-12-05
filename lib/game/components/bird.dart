import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';

class _SkinSpriteCache {
  const _SkinSpriteCache({
    required this.wingFrames,
    required this.hitSprite,
  });

  final List<Sprite> wingFrames;
  final Sprite? hitSprite;
}

/// Controllable player bird supporting all 20 custom skins, cached sprite frames,
/// realistic gravity, flap impulse, wing animation, velocity tilt, and revive shield.
class BirdComponent extends PositionComponent {
  BirdComponent({
    required double startX,
    BirdSkinData? initialSkin,
  })  : _skin = initialSkin ?? BirdSkinCatalog.allSkins.first,
        super(
          position: Vector2(
            startX,
            GameConfig.playableHeight * GameConfig.birdStartYRatio,
          ),
          size: Vector2(GameConfig.birdWidth, GameConfig.birdHeight),
          anchor: Anchor.center,
        );

  BirdSkinData _skin;
  final Map<String, _SkinSpriteCache> _spriteCache = {};
  List<Sprite> _wingFrames = const [];
  Sprite? _hitSprite;

  double velocityY = 0.0;
  bool isHit = false;
  double invulnerableSeconds = 0.0;

  double _readyTime = 0.0;
  double _animTimer = 0.0;
  int _frameIndex = 0;

  static const List<int> _frameSequence = [0, 1, 2, 1];
  static const Offset _shieldCenter = Offset(
    GameConfig.birdWidth * 0.5,
    GameConfig.birdHeight * 0.5,
  );
  static const double _shieldRadius = GameConfig.birdWidth * 0.52;

  // Fallback paints if sprite image isn't available
  final Paint _bodyPaint = Paint()..color = AppColors.sunnyYellow;
  final Paint _bellyPaint = Paint()..color = const Color(0xFFFFF5CC);
  final Paint _beakPaint = Paint()..color = AppColors.flameOrange;
  final Paint _outlinePaint = Paint()
    ..color = AppColors.inkOutline
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6;
  final Paint _eyeWhite = Paint()..color = const Color(0xFFFFFFFF);
  final Paint _eyeDark = Paint()..color = const Color(0xFF1F2233);
  final Paint _shieldPaint = Paint()
    ..color = const Color(0x994AF6D6)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.2;
  final Paint _legendAuraPaint = Paint()..color = const Color(0x36FFD54F);

  BirdSkinData get skin => _skin;
  bool get isInvulnerable => invulnerableSeconds > 0;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _syncSkinPaints(_skin);
    await _loadSkinSprites(_skin);
  }

  /// Dynamically updates the equipped skin in active gameplay & shop previews.
  Future<void> applySkin(BirdSkinData nextSkin) async {
    if (_skin.id == nextSkin.id && _wingFrames.isNotEmpty) return;
    _skin = nextSkin;
    _syncSkinPaints(nextSkin);
    await _loadSkinSprites(nextSkin);
  }

  /// Releases decoded sprite caches for inactive skins under memory pressure.
  void trimUnusedCache() {
    _spriteCache.removeWhere((id, _) => id != _skin.id);
  }

  /// Drops all cached sprite wrappers on game disposal so decoded ui.Images free immediately.
  void clearAllCache() {
    _spriteCache.clear();
    _wingFrames = const [];
    _hitSprite = null;
  }

  void _syncSkinPaints(BirdSkinData target) {
    _bodyPaint.color = target.accentColor;
    _legendAuraPaint.color = target.secondaryColor.withValues(alpha: 0.24);
  }

  Future<void> _loadSkinSprites(BirdSkinData targetSkin) async {
    final cached = _spriteCache[targetSkin.id];
    if (cached != null) {
      _wingFrames = cached.wingFrames;
      _hitSprite = cached.hitSprite;
      return;
    }

    final up = await _tryLoad(targetSkin.flameUp);
    final mid = await _tryLoad(targetSkin.flameMid);
    final down = await _tryLoad(targetSkin.flameDown);
    final hit = await _tryLoad(targetSkin.flameHit);

    if (up != null && mid != null && down != null) {
      // Retain only the active skin's decoded sprites to keep native GPU RAM flat.
      _spriteCache.clear();
      final entry = _SkinSpriteCache(
        wingFrames: [up, mid, down],
        hitSprite: hit,
      );
      _spriteCache[targetSkin.id] = entry;
      _wingFrames = entry.wingFrames;
      _hitSprite = entry.hitSprite;
    }
  }

  Future<Sprite?> _tryLoad(String path) async {
    final game = findGame();
    if (game == null) return null;
    try {
      final image = await game.images.load(path);
      return Sprite(image);
    } catch (_) {
      return null;
    }
  }

  void reset(double startX) {
    position.setValues(
      startX,
      GameConfig.playableHeight * GameConfig.birdStartYRatio,
    );
    velocityY = 0.0;
    angle = 0.0;
    isHit = false;
    invulnerableSeconds = 0.0;
    _readyTime = 0.0;
    _animTimer = 0.0;
    _frameIndex = 0;
  }

  void revive() {
    position.y = GameConfig.playableHeight * GameConfig.birdStartYRatio;
    velocityY = GameConfig.jumpVelocity * 0.55;
    angle = 0.0;
    isHit = false;
    invulnerableSeconds = 1.4;
    _frameIndex = 0;
  }

  void updateX(double x) {
    position.x = x;
  }

  void flap() {
    velocityY = GameConfig.jumpVelocity;
    _frameIndex = 0;
    _animTimer = 0.0;
  }

  void markHit() {
    isHit = true;
  }

  void updateReadyHover(double dt) {
    final clampedDt = dt.clamp(0.0, 0.05);
    _readyTime += clampedDt;
    const baseY = GameConfig.playableHeight * GameConfig.birdStartYRatio;
    position.y = baseY + math.sin(_readyTime * 4.4) * 7.5;
    angle = math.sin(_readyTime * 4.4) * 0.06;
    _advanceWingAnimation(clampedDt, speedMultiplier: 0.9);
  }

  void updateFlight(double dt) {
    final clampedDt = dt.clamp(0.0, 0.05);
    if (invulnerableSeconds > 0) {
      invulnerableSeconds = math.max(0.0, invulnerableSeconds - clampedDt);
    }

    velocityY = math.min(
      velocityY + GameConfig.gravity * clampedDt,
      GameConfig.maxFallSpeed,
    );
    position.y += velocityY * clampedDt;

    final double targetAngle;
    if (velocityY < 0) {
      targetAngle = GameConfig.maxTiltUpRad;
    } else {
      final fallRatio = (velocityY / GameConfig.maxFallSpeed).clamp(0.0, 1.0);
      targetAngle = lerpDoubleSafe(
        GameConfig.maxTiltUpRad * 0.25,
        GameConfig.maxTiltDownRad,
        math.pow(fallRatio, 1.25).toDouble(),
      );
    }

    final blend = (clampedDt * 12.0).clamp(0.0, 1.0);
    angle = lerpDoubleSafe(angle, targetAngle, blend);

    final wingBoost = velocityY < 100 ? 1.35 : 0.75;
    _advanceWingAnimation(clampedDt, speedMultiplier: wingBoost);
  }

  void _advanceWingAnimation(double dt, {required double speedMultiplier}) {
    _animTimer += dt * speedMultiplier * _skin.wingBeatMultiplier;
    if (_animTimer >= GameConfig.wingFrameStepTime) {
      _animTimer -= GameConfig.wingFrameStepTime;
      _frameIndex = (_frameIndex + 1) % _frameSequence.length;
    }
  }

  static double lerpDoubleSafe(double a, double b, double t) => a + (b - a) * t;

  @override
  void render(Canvas canvas) {
    if (_skin.hasLegendAura && !isHit) {
      canvas.drawCircle(_shieldCenter, _shieldRadius * 1.05, _legendAuraPaint);
    }

    if (isHit && _hitSprite != null) {
      _hitSprite!.render(canvas, size: size);
      return;
    }

    if (_wingFrames.isNotEmpty) {
      final spriteIndex = _frameSequence[_frameIndex % _frameSequence.length];
      _wingFrames[spriteIndex].render(canvas, size: size);
    } else {
      _bodyPaint.color = _skin.accentColor;
      final rect = Rect.fromLTWH(2, 2, size.x - 10, size.y - 4);
      canvas.drawOval(rect, _bodyPaint);
      canvas.drawOval(
        Rect.fromLTWH(10, size.y * 0.45, size.x * 0.48, size.y * 0.42),
        _bellyPaint,
      );
      canvas.drawOval(rect, _outlinePaint);
      canvas.drawCircle(Offset(size.x * 0.62, size.y * 0.38), 7, _eyeWhite);
      canvas.drawCircle(Offset(size.x * 0.64, size.y * 0.38), 3.6, _eyeDark);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(size.x * 0.72, size.y * 0.46, 14, 9),
          const Radius.circular(4),
        ),
        _beakPaint,
      );
    }

    if (isInvulnerable) {
      canvas.drawCircle(_shieldCenter, _shieldRadius, _shieldPaint);
    }
  }
}
