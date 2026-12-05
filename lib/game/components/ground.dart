import 'dart:ui';

import 'package:flame/components.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/theme/app_colors.dart';

/// Scrolling foreground grass + soil floor strip with zero per-frame allocations.
class GroundComponent extends Component {
  GroundComponent({required this.worldWidth}) {
    _syncFallbackRects();
  }

  double worldWidth;
  Sprite? _groundSprite;

  static const double _tileWidth = 224.0;
  double _scrollOffset = 0.0;
  double _scrollSpeed = GameConfig.baseScrollSpeed;
  bool _isFrozen = false;

  final Vector2 _tmpPos = Vector2.zero();
  final Vector2 _tmpSize = Vector2(_tileWidth + 1, GameConfig.groundHeight);
  Rect _grassRect = Rect.zero;
  Rect _soilRect = Rect.zero;
  Rect _borderRect = Rect.zero;

  final Paint _grassFallback = Paint()..color = AppColors.grassTop;
  final Paint _soilFallback = Paint()..color = AppColors.soilWarm;
  final Paint _borderFallback = Paint()..color = const Color(0xFF1F6B30);

  void _syncFallbackRects() {
    const topY = GameConfig.playableHeight;
    const height = GameConfig.groundHeight;
    _grassRect = Rect.fromLTWH(0, topY, worldWidth, 28);
    _soilRect = Rect.fromLTWH(0, topY + 28, worldWidth, height - 28);
    _borderRect = Rect.fromLTWH(0, topY, worldWidth, 3);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    try {
      final image = await findGame()!.images.load(AssetPaths.groundTile);
      _groundSprite = Sprite(image);
    } catch (_) {
      _groundSprite = null;
    }
  }

  void updateWorldWidth(double width) {
    if ((width - worldWidth).abs() > 0.5) {
      worldWidth = width;
      _syncFallbackRects();
    }
  }

  void setMotion({required double scrollSpeed, required bool frozen}) {
    _scrollSpeed = scrollSpeed;
    _isFrozen = frozen;
  }

  void reset() {
    _scrollOffset = 0.0;
    _scrollSpeed = GameConfig.baseScrollSpeed;
    _isFrozen = false;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_isFrozen) return;
    final clampedDt = dt.clamp(0.0, 0.05);
    _scrollOffset = (_scrollOffset + _scrollSpeed * clampedDt) % _tileWidth;
  }

  @override
  void render(Canvas canvas) {
    const topY = GameConfig.playableHeight;

    if (_groundSprite != null) {
      var x = -_scrollOffset;
      while (x < worldWidth) {
        _tmpPos.setValues(x, topY);
        _groundSprite!.render(canvas, position: _tmpPos, size: _tmpSize);
        x += _tileWidth;
      }
      return;
    }

    canvas.drawRect(_grassRect, _grassFallback);
    canvas.drawRect(_soilRect, _soilFallback);
    canvas.drawRect(_borderRect, _borderFallback);
  }
}
