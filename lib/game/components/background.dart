import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show Alignment, LinearGradient;
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/theme/app_colors.dart';

class _CloudTrack {
  _CloudTrack({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.speed,
    required this.spriteIndex,
  }) : sizeVec = Vector2(width, height);

  double x;
  final double y;
  final double width;
  final double height;
  final double speed;
  final int spriteIndex;
  final Vector2 sizeVec;
}

/// Multi-layered parallax sky, sun glow, floating clouds, and distant hills
/// with cached geometry and zero per-frame object allocations.
class SkyBackgroundComponent extends Component {
  SkyBackgroundComponent({required this.worldWidth}) {
    _rebuildSkyShader();
  }

  double worldWidth;

  Sprite? _sunGlowSprite;
  Sprite? _hillsFarSprite;
  Sprite? _hillsNearSprite;
  final List<Sprite> _cloudSprites = [];
  final List<_CloudTrack> _clouds = [];

  double _farOffset = 0;
  double _nearOffset = 0;
  double _scrollMultiplier = 1.0;
  bool _isFrozen = false;

  final Paint _skyPaint = Paint();
  final Paint _sunFallbackPaint = Paint()..color = const Color(0x55FFF5A6);
  final Paint _farFallbackPaint = Paint()..color = const Color(0xFF8CD5F2);
  final Paint _nearFallbackPaint = Paint()..color = const Color(0xFF56C995);
  final Paint _cloudFallbackPaint = Paint()..color = const Color(0xEBFFFFFF);

  double _cachedGradientWidth = -1;
  Rect _skyRect = Rect.zero;
  Image? _cachedStaticSkyImage;
  Rect _staticSkySrcRect = Rect.zero;
  final Paint _staticSkyPaint = Paint();
  final Vector2 _tmpPos = Vector2.zero();
  final Vector2 _sunSize = Vector2(128, 128);
  final Vector2 _farTileSize = Vector2(513, 150);
  final Vector2 _nearTileSize = Vector2(513, 118);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _sunGlowSprite = await _tryLoadSprite(AssetPaths.sunGlow);
    _hillsFarSprite = await _tryLoadSprite(AssetPaths.bgHillsFar);
    _hillsNearSprite = await _tryLoadSprite(AssetPaths.bgHillsNear);

    for (final path in [
      AssetPaths.cloud1,
      AssetPaths.cloud2,
      AssetPaths.cloud3,
    ]) {
      final s = await _tryLoadSprite(path);
      if (s != null) {
        _cloudSprites.add(s);
      }
    }

    _seedClouds();
    _rebuildSkyShader(forceBake: true);
  }

  @override
  void onRemove() {
    _cachedStaticSkyImage?.dispose();
    _cachedStaticSkyImage = null;
    super.onRemove();
  }

  Future<Sprite?> _tryLoadSprite(String path) async {
    final game = findGame();
    if (game == null) return null;
    try {
      final image = await game.images.load(path);
      return Sprite(image);
    } catch (_) {
      return null;
    }
  }

  void _seedClouds() {
    _clouds
      ..clear()
      ..addAll([
        _CloudTrack(
          x: 40,
          y: 86,
          width: 132,
          height: 62,
          speed: 14,
          spriteIndex: 0,
        ),
        _CloudTrack(
          x: 240,
          y: 165,
          width: 164,
          height: 70,
          speed: 19,
          spriteIndex: 1,
        ),
        _CloudTrack(
          x: 410,
          y: 112,
          width: 112,
          height: 54,
          speed: 12,
          spriteIndex: 2,
        ),
      ]);
  }

  void _rebuildSkyShader({bool forceBake = false}) {
    if (!forceBake && _cachedGradientWidth == worldWidth) return;
    _cachedGradientWidth = worldWidth;
    _skyRect = Rect.fromLTWH(
      0,
      0,
      math.max(1.0, worldWidth),
      GameConfig.playableHeight + 4.0,
    );
    _skyPaint.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        AppColors.skyTop,
        AppColors.skyMid,
        AppColors.skyBottom,
      ],
      stops: [0.0, 0.56, 1.0],
    ).createShader(_skyRect);

    _bakeStaticSkyBackdrop();
  }

  void _bakeStaticSkyBackdrop() {
    final w = math.max(1, _skyRect.width.ceil());
    final h = math.max(1, _skyRect.height.ceil());
    try {
      final recorder = PictureRecorder();
      final c = Canvas(recorder);
      c.drawRect(_skyRect, _skyPaint);
      final sunX = math.max(200.0, worldWidth - 135.0);
      if (_sunGlowSprite != null) {
        _tmpPos.setValues(sunX, 34);
        _sunGlowSprite!.render(c, position: _tmpPos, size: _sunSize);
      } else {
        c.drawCircle(Offset(sunX + 64, 98), 44, _sunFallbackPaint);
      }
      final picture = recorder.endRecording();
      final baked = picture.toImageSync(w, h);
      picture.dispose();
      _cachedStaticSkyImage?.dispose();
      _cachedStaticSkyImage = baked;
      _staticSkySrcRect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    } catch (_) {
      _cachedStaticSkyImage = null;
    }
  }

  void updateWorldWidth(double width) {
    if ((width - worldWidth).abs() > 0.5) {
      worldWidth = width;
      _rebuildSkyShader();
    }
  }

  void setMotion({required double scrollSpeed, required bool frozen}) {
    _isFrozen = frozen;
    _scrollMultiplier =
        (scrollSpeed / GameConfig.baseScrollSpeed).clamp(0.5, 2.2);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_isFrozen) return;

    final clampedDt = dt.clamp(0.0, 0.05);
    for (var i = 0; i < _clouds.length; i++) {
      final cloud = _clouds[i];
      cloud.x -= cloud.speed * (0.7 + 0.3 * _scrollMultiplier) * clampedDt;
      if (cloud.x + cloud.width < -20) {
        cloud.x = math.max(worldWidth, 500) + 30 + (i * 42);
      }
    }

    _farOffset = (_farOffset + 22.0 * _scrollMultiplier * clampedDt) % 512.0;
    _nearOffset = (_nearOffset + 52.0 * _scrollMultiplier * clampedDt) % 512.0;
  }

  @override
  void render(Canvas canvas) {
    final baked = _cachedStaticSkyImage;
    if (baked != null) {
      canvas.drawImageRect(baked, _staticSkySrcRect, _skyRect, _staticSkyPaint);
    } else {
      canvas.drawRect(_skyRect, _skyPaint);
      final sunX = math.max(200.0, worldWidth - 135.0);
      if (_sunGlowSprite != null) {
        _tmpPos.setValues(sunX, 34);
        _sunGlowSprite!.render(canvas, position: _tmpPos, size: _sunSize);
      } else {
        canvas.drawCircle(Offset(sunX + 64, 98), 44, _sunFallbackPaint);
      }
    }

    // Drifting clouds
    final cloudSpriteCount = _cloudSprites.length;
    for (var i = 0; i < _clouds.length; i++) {
      final cloud = _clouds[i];
      if (cloudSpriteCount > 0) {
        final sprite = _cloudSprites[cloud.spriteIndex % cloudSpriteCount];
        canvas.drawImageRect(
          sprite.image,
          sprite.src,
          Rect.fromLTWH(cloud.x, cloud.y, cloud.width, cloud.height),
          sprite.paint,
        );
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cloud.x, cloud.y, cloud.width, cloud.height * 0.7),
            const Radius.circular(24),
          ),
          _cloudFallbackPaint,
        );
      }
    }

    // Far hills layer
    _renderTiledLayer(
      canvas: canvas,
      sprite: _hillsFarSprite,
      tileWidth: 512,
      tileSizeVec: _farTileSize,
      tileHeight: 150,
      offset: _farOffset,
      topY: GameConfig.playableHeight - 136,
      fallbackPaint: _farFallbackPaint,
    );

    // Near hills layer
    _renderTiledLayer(
      canvas: canvas,
      sprite: _hillsNearSprite,
      tileWidth: 512,
      tileSizeVec: _nearTileSize,
      tileHeight: 118,
      offset: _nearOffset,
      topY: GameConfig.playableHeight - 104,
      fallbackPaint: _nearFallbackPaint,
    );
  }

  void _renderTiledLayer({
    required Canvas canvas,
    required Sprite? sprite,
    required double tileWidth,
    required Vector2 tileSizeVec,
    required double tileHeight,
    required double offset,
    required double topY,
    required Paint fallbackPaint,
  }) {
    var x = -offset;
    while (x < worldWidth) {
      if (sprite != null) {
        canvas.drawImageRect(
          sprite.image,
          sprite.src,
          Rect.fromLTWH(x, topY, tileSizeVec.x, tileSizeVec.y),
          sprite.paint,
        );
      } else {
        canvas.drawRect(
          Rect.fromLTWH(x, topY + 26, tileWidth + 1, tileHeight),
          fallbackPaint,
        );
      }
      x += tileWidth;
    }
  }
}
