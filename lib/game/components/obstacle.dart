import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/constants/game_config.dart';

/// A single pooled upper + lower obstacle column pair with cached collision/draw
/// rects and duplicate-score protection.
class ObstaclePair extends Component {
  ObstaclePair({
    required double startX,
    required double gapCenterY,
    required double gapHeight,
    required void Function(ObstaclePair pair) onPassed,
    void Function(ObstaclePair pair)? onDespawn,
  }) {
    configure(
      startX: startX,
      gapCenterY: gapCenterY,
      gapHeight: gapHeight,
      onPassed: onPassed,
      onDespawn: onDespawn,
    );
  }

  /// Empty constructor for object pooling in [ObstacleManager].
  ObstaclePair.pooled();

  double _x = 0.0;
  double gapCenterY = 340.0;
  double gapHeight = GameConfig.baseGapHeight;
  void Function(ObstaclePair pair)? _onPassed;
  void Function(ObstaclePair pair)? _onDespawn;

  bool hasScored = false;
  bool isPooledInactive = false;

  Sprite? _bodySprite;
  Sprite? _capSprite;

  // Cached geometry updated only when position changes (zero per-frame Rect allocs).
  double _gapTop = 0.0;
  double _gapBottom = 0.0;
  Rect _topBodyRect = Rect.zero;
  Rect _topCapRect = Rect.zero;
  Rect _bottomCapRect = Rect.zero;
  Rect _bottomBodyRect = Rect.zero;
  RRect _topCapFallbackRRect = RRect.zero;
  RRect _bottomCapFallbackRRect = RRect.zero;

  final Vector2 _tmpPos = Vector2.zero();
  final Vector2 _tmpSize = Vector2.zero();

  // Pre-allocated fallback paints (never allocated inside render)
  final Paint _pipeFill = Paint()..color = const Color(0xFF2CC87C);
  final Paint _pipeHighlight = Paint()..color = const Color(0xFF8EF4BE);
  final Paint _pipeOutline = Paint()
    ..color = const Color(0xFF144B32)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.0;

  static const double _bodyOffsetX =
      (GameConfig.obstacleCapWidth - GameConfig.obstacleWidth) * 0.5;

  double get x => _x;
  double get centerX => _x + GameConfig.obstacleCapWidth * 0.5;
  double get gapTop => _gapTop;
  double get gapBottom => _gapBottom;

  Rect get topBodyRect => _topBodyRect;
  Rect get topCapRect => _topCapRect;
  Rect get bottomCapRect => _bottomCapRect;
  Rect get bottomBodyRect => _bottomBodyRect;

  void setSharedSprites({Sprite? bodySprite, Sprite? capSprite}) {
    if (bodySprite != null) _bodySprite = bodySprite;
    if (capSprite != null) _capSprite = capSprite;
  }

  void configure({
    required double startX,
    required double gapCenterY,
    required double gapHeight,
    required void Function(ObstaclePair pair) onPassed,
    void Function(ObstaclePair pair)? onDespawn,
    Sprite? bodySprite,
    Sprite? capSprite,
  }) {
    _x = startX;
    this.gapCenterY = gapCenterY;
    this.gapHeight = gapHeight;
    _onPassed = onPassed;
    _onDespawn = onDespawn;
    hasScored = false;
    isPooledInactive = false;
    if (bodySprite != null) _bodySprite = bodySprite;
    if (capSprite != null) _capSprite = capSprite;

    _gapTop = math.max(
      GameConfig.obstacleCapHeight + 8.0,
      gapCenterY - gapHeight * 0.5,
    );
    _gapBottom = math.min(
      GameConfig.playableHeight - GameConfig.obstacleCapHeight - 8.0,
      gapCenterY + gapHeight * 0.5,
    );
    _syncRects();
  }

  void _syncRects() {
    final bodyX = _x + _bodyOffsetX;
    final topCapTop = math.max(0.0, _gapTop - GameConfig.obstacleCapHeight);
    final bottomBodyTop = _gapBottom + GameConfig.obstacleCapHeight;
    final bottomBodyHeight =
        math.max(0.0, GameConfig.playableHeight - bottomBodyTop);

    _topBodyRect = Rect.fromLTWH(
      bodyX,
      0,
      GameConfig.obstacleWidth,
      topCapTop,
    );
    _topCapRect = Rect.fromLTWH(
      _x,
      topCapTop,
      GameConfig.obstacleCapWidth,
      GameConfig.obstacleCapHeight,
    );
    _bottomCapRect = Rect.fromLTWH(
      _x,
      _gapBottom,
      GameConfig.obstacleCapWidth,
      GameConfig.obstacleCapHeight,
    );
    _bottomBodyRect = Rect.fromLTWH(
      bodyX,
      bottomBodyTop,
      GameConfig.obstacleWidth,
      bottomBodyHeight,
    );

    if (_capSprite == null) {
      _topCapFallbackRRect = RRect.fromRectAndRadius(
        _topCapRect,
        const Radius.circular(6),
      );
      _bottomCapFallbackRRect = RRect.fromRectAndRadius(
        _bottomCapRect,
        const Radius.circular(6),
      );
    }
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _bodySprite ??= await _tryLoad(AssetPaths.pipeBody);
    _capSprite ??= await _tryLoad(AssetPaths.pipeCap);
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

  /// Advances the obstacle horizontally, checks bird passage, and despawns offscreen.
  void advance({
    required double dt,
    required double scrollSpeed,
    required double birdCenterX,
  }) {
    if (isPooledInactive) return;
    _x -= scrollSpeed * dt;
    _syncRects();

    if (!hasScored && centerX < birdCenterX) {
      hasScored = true;
      _onPassed?.call(this);
    }

    if (_x + GameConfig.obstacleCapWidth < -24.0) {
      if (_onDespawn != null) {
        _onDespawn!(this);
      } else {
        removeFromParent();
      }
    }
  }

  @override
  void render(Canvas canvas) {
    if (isPooledInactive) return;
    _renderPipeColumn(canvas, _topBodyRect, _topCapRect, _topCapFallbackRRect);
    _renderPipeColumn(
      canvas,
      _bottomBodyRect,
      _bottomCapRect,
      _bottomCapFallbackRRect,
    );
  }

  void _renderPipeColumn(
    Canvas canvas,
    Rect bodyRect,
    Rect capRect,
    RRect fallbackRRect,
  ) {
    if (bodyRect.height > 0.5) {
      if (_bodySprite != null) {
        _tmpPos.setValues(bodyRect.left, bodyRect.top);
        _tmpSize.setValues(bodyRect.width, bodyRect.height);
        _bodySprite!.render(canvas, position: _tmpPos, size: _tmpSize);
      } else {
        canvas.drawRect(bodyRect, _pipeFill);
        canvas.drawRect(
          Rect.fromLTWH(bodyRect.left + 8, bodyRect.top, 10, bodyRect.height),
          _pipeHighlight,
        );
        canvas.drawRect(bodyRect, _pipeOutline);
      }
    }

    if (_capSprite != null) {
      _tmpPos.setValues(capRect.left, capRect.top);
      _tmpSize.setValues(capRect.width, capRect.height);
      _capSprite!.render(canvas, position: _tmpPos, size: _tmpSize);
    } else {
      canvas.drawRRect(fallbackRRect, _pipeFill);
      canvas.drawRRect(fallbackRRect, _pipeOutline);
    }
  }
}
