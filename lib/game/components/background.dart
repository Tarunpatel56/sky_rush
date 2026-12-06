import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:sky_rush/core/constants/game_config.dart';

/// Gradually evolving sky phases experienced during flight.
enum SkyPhase {
  morning,
  daytime,
  sunset,
  night,
}

class _CloudSlot {
  _CloudSlot({
    required this.x,
    required this.y,
    required this.scale,
    required this.speedFactor,
  });

  double x;
  double y;
  double scale;
  double speedFactor;
}

class _StarSlot {
  const _StarSlot({
    required this.xFraction,
    required this.y,
    required this.radius,
    required this.phase,
    required this.speed,
  });

  final double xFraction;
  final double y;
  final double radius;
  final double phase;
  final double speed;
}

class _SkyKeyframe {
  const _SkyKeyframe({
    required this.top,
    required this.mid,
    required this.bottom,
    required this.farHill,
    required this.nearHill,
    required this.cloud,
    required this.cloudAlpha,
    required this.sunAlpha,
    required this.moonAlpha,
    required this.starAlpha,
  });

  final Color top;
  final Color mid;
  final Color bottom;
  final Color farHill;
  final Color nearHill;
  final Color cloud;
  final double cloudAlpha;
  final double sunAlpha;
  final double moonAlpha;
  final double starAlpha;
}

/// Multi-layer parallax sky backdrop with smooth Day/Night transitions.
///
/// Cycles gradually across Morning, Bright Daytime, Evening/Sunset, and Night
/// with Sun, Moon, twinkling stars, drifting tinted clouds, and tiled hills.
/// Pre-allocates all paints, star/cloud pools, and hill paths and quantizes sky
/// gradient shader updates to preserve steady 60 FPS on Android devices.
class SkyBackgroundComponent extends Component {
  SkyBackgroundComponent({
    required this.worldWidth,
    bool dynamicEnabled = true,
  }) : _isDynamicCycle = dynamicEnabled {
    _initClouds();
    _initStars();
    _rebuildHillPaths();
    _syncAtmosphereColors();
  }

  double worldWidth;

  bool _isDynamicCycle;
  double _scrollSpeed = GameConfig.baseScrollSpeed;
  bool _frozen = false;

  static const double _cycleDurationSeconds = 72.0;
  static const double _fixedDaytimeProgress = 0.25;
  // Start slightly into bright morning/day so first launch feels vibrant.
  double _cycleElapsed = _cycleDurationSeconds * 0.14;
  double _twinkleClock = 0.0;

  double _farHillOffset = 0.0;
  double _nearHillOffset = 0.0;
  static const double _hillTileWidth = 560.0;

  final List<_CloudSlot> _clouds = <_CloudSlot>[];
  final List<_StarSlot> _stars = <_StarSlot>[];

  late final Path _farHillPath;
  late final Path _nearHillPath;

  // Pre-allocated paints (never constructed inside render).
  final Paint _skyPaint = Paint();
  final Paint _sunGlowPaint = Paint();
  final Paint _sunCorePaint = Paint();
  final Paint _moonGlowPaint = Paint();
  final Paint _moonCorePaint = Paint();
  final Paint _moonCraterPaint = Paint();
  final Paint _starPaint = Paint();
  final Paint _cloudPaint = Paint();
  final Paint _farHillPaint = Paint();
  final Paint _nearHillPaint = Paint();

  // Cached sky gradient shader so GPUs aren't hammered by per-frame shaders.
  int _lastShaderBucket = -1;
  double _lastShaderWidth = -1;

  // Current interpolated palette state (exposed cleanly for tests/observers).
  Color _topColor = _keyframes[1].top;
  Color _midColor = _keyframes[1].mid;
  Color _bottomColor = _keyframes[1].bottom;
  Color _farHillColor = _keyframes[1].farHill;
  Color _nearHillColor = _keyframes[1].nearHill;
  Color _cloudColor = _keyframes[1].cloud;
  double _cloudAlpha = _keyframes[1].cloudAlpha;
  double _sunAlpha = _keyframes[1].sunAlpha;
  double _moonAlpha = _keyframes[1].moonAlpha;
  double _starAlpha = _keyframes[1].starAlpha;

  static const List<_SkyKeyframe> _keyframes = <_SkyKeyframe>[
    // 0.00 - Morning
    _SkyKeyframe(
      top: Color(0xFF3E9CFF),
      mid: Color(0xFF7AD2FF),
      bottom: Color(0xFFFFE5B4),
      farHill: Color(0xFF79D472),
      nearHill: Color(0xFF4EB848),
      cloud: Color(0xFFFFFBF2),
      cloudAlpha: 0.92,
      sunAlpha: 0.95,
      moonAlpha: 0.0,
      starAlpha: 0.0,
    ),
    // 0.25 - Bright Daytime
    _SkyKeyframe(
      top: Color(0xFF1E9CFF),
      mid: Color(0xFF54C4FF),
      bottom: Color(0xFFB5ECFF),
      farHill: Color(0xFF7ED86D),
      nearHill: Color(0xFF47C446),
      cloud: Color(0xFFFFFFFF),
      cloudAlpha: 0.94,
      sunAlpha: 1.0,
      moonAlpha: 0.0,
      starAlpha: 0.0,
    ),
    // 0.50 - Evening / Sunset
    _SkyKeyframe(
      top: Color(0xFF483B8A),
      mid: Color(0xFFE46B5C),
      bottom: Color(0xFFFFC876),
      farHill: Color(0xFF5D8F68),
      nearHill: Color(0xFF3A7B47),
      cloud: Color(0xFFFFD6B2),
      cloudAlpha: 0.90,
      sunAlpha: 0.85,
      moonAlpha: 0.08,
      starAlpha: 0.22,
    ),
    // 0.75 - Night
    _SkyKeyframe(
      top: Color(0xFF0B1433),
      mid: Color(0xFF172754),
      bottom: Color(0xFF284078),
      farHill: Color(0xFF286650),
      nearHill: Color(0xFF1C5339),
      cloud: Color(0xFF7B93BC),
      cloudAlpha: 0.52,
      sunAlpha: 0.0,
      moonAlpha: 0.96,
      starAlpha: 0.95,
    ),
  ];

  bool get dynamicEnabled => _isDynamicCycle;
  int get starCount => _stars.length;
  Color get currentTopColor => _topColor;
  Color get currentBottomColor => _bottomColor;

  double get cycleProgress => _isDynamicCycle
      ? ((_cycleElapsed % _cycleDurationSeconds) / _cycleDurationSeconds)
      : _fixedDaytimeProgress;

  SkyPhase get currentPhase {
    final p = cycleProgress;
    if (p < 0.20) return SkyPhase.morning;
    if (p < 0.45) return SkyPhase.daytime;
    if (p < 0.70) return SkyPhase.sunset;
    return SkyPhase.night;
  }

  /// Sets sky cycle toggle; disabling smoothly fixes the sky at bright daytime.
  void setDynamicEnabled(bool enabled) {
    if (_isDynamicCycle == enabled) return;
    _isDynamicCycle = enabled;
    _lastShaderBucket = -1;
    _syncAtmosphereColors();
  }

  void setMotion({required double scrollSpeed, required bool frozen}) {
    _scrollSpeed = scrollSpeed;
    _frozen = frozen;
  }

  void updateWorldWidth(double width) {
    if ((width - worldWidth).abs() > 1.0) {
      worldWidth = width;
      _lastShaderWidth = -1;
    }
  }

  void _initClouds() {
    _clouds.clear();
    const scales = <double>[1.05, 0.78, 1.18, 0.88, 0.95, 0.72];
    const ys = <double>[95, 165, 118, 222, 148, 265];
    const speeds = <double>[0.12, 0.09, 0.14, 0.08, 0.11, 0.07];
    for (var i = 0; i < 6; i++) {
      _clouds.add(
        _CloudSlot(
          x: i * 165.0 + 30.0,
          y: ys[i],
          scale: scales[i],
          speedFactor: speeds[i],
        ),
      );
    }
  }

  void _initStars() {
    _stars.clear();
    final rng = math.Random(4207);
    for (var i = 0; i < 32; i++) {
      _stars.add(
        _StarSlot(
          xFraction: rng.nextDouble(),
          y: 34.0 + rng.nextDouble() * 340.0,
          radius: 1.2 + rng.nextDouble() * 1.9,
          phase: rng.nextDouble() * math.pi * 2.0,
          speed: 1.4 + rng.nextDouble() * 2.2,
        ),
      );
    }
  }

  void _rebuildHillPaths() {
    final playBottom = GameConfig.playableHeight;
    _farHillPath = _buildPeriodicHillPath(
      baseY: playBottom - 54.0,
      playBottom: playBottom + 4.0,
      amp1: 24.0,
      amp2: 11.0,
      phaseShift: 0.4,
    );
    _nearHillPath = _buildPeriodicHillPath(
      baseY: playBottom - 26.0,
      playBottom: playBottom + 4.0,
      amp1: 18.0,
      amp2: 8.0,
      phaseShift: 1.9,
    );
  }

  Path _buildPeriodicHillPath({
    required double baseY,
    required double playBottom,
    required double amp1,
    required double amp2,
    required double phaseShift,
  }) {
    final path = Path()..moveTo(0, playBottom);
    const steps = 28;
    for (var i = 0; i <= steps; i++) {
      final frac = i / steps;
      final x = frac * _hillTileWidth;
      final angle = frac * math.pi * 2.0;
      final y = baseY -
          math.sin(angle + phaseShift).abs() * amp1 -
          math.sin(angle * 2.0 + phaseShift * 0.7) * amp2;
      path.lineTo(x, y);
    }
    path
      ..lineTo(_hillTileWidth, playBottom)
      ..close();
    return path;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_frozen || dt <= 0) return;

    _twinkleClock += dt;
    if (_isDynamicCycle) {
      _cycleElapsed = (_cycleElapsed + dt) % _cycleDurationSeconds;
    }

    _farHillOffset =
        (_farHillOffset + _scrollSpeed * 0.14 * dt) % _hillTileWidth;
    _nearHillOffset =
        (_nearHillOffset + _scrollSpeed * 0.25 * dt) % _hillTileWidth;

    final wrapRight = math.max(worldWidth, 450.0) + 120.0;
    for (var i = 0; i < _clouds.length; i++) {
      final c = _clouds[i];
      c.x -= _scrollSpeed * c.speedFactor * dt;
      if (c.x < -120.0) {
        c.x = wrapRight + (i % 3) * 55.0;
      }
    }

    _syncAtmosphereColors();
  }

  void _syncAtmosphereColors() {
    final p = cycleProgress;
    final scaled = p * _keyframes.length;
    final indexA = scaled.floor() % _keyframes.length;
    final indexB = (indexA + 1) % _keyframes.length;
    final rawT = scaled - scaled.floor();
    // Smoothstep easing prevents harsh linear corner turns between phases.
    final t = rawT * rawT * (3.0 - 2.0 * rawT);

    final a = _keyframes[indexA];
    final b = _keyframes[indexB];

    _topColor = Color.lerp(a.top, b.top, t)!;
    _midColor = Color.lerp(a.mid, b.mid, t)!;
    _bottomColor = Color.lerp(a.bottom, b.bottom, t)!;
    _farHillColor = Color.lerp(a.farHill, b.farHill, t)!;
    _nearHillColor = Color.lerp(a.nearHill, b.nearHill, t)!;
    _cloudColor = Color.lerp(a.cloud, b.cloud, t)!;
    _cloudAlpha = ui.lerpDouble(a.cloudAlpha, b.cloudAlpha, t) ?? 0.9;
    _sunAlpha = ui.lerpDouble(a.sunAlpha, b.sunAlpha, t) ?? 0.0;
    _moonAlpha = ui.lerpDouble(a.moonAlpha, b.moonAlpha, t) ?? 0.0;
    _starAlpha = ui.lerpDouble(a.starAlpha, b.starAlpha, t) ?? 0.0;
  }

  void _ensureSkyShader() {
    final bucket = (cycleProgress * 180.0).round();
    if (bucket == _lastShaderBucket &&
        (worldWidth - _lastShaderWidth).abs() < 1.0 &&
        _skyPaint.shader != null) {
      return;
    }
    _lastShaderBucket = bucket;
    _lastShaderWidth = worldWidth;
    _skyPaint.shader = ui.Gradient.linear(
      Offset.zero,
      Offset(0, GameConfig.playableHeight + 10.0),
      <Color>[_topColor, _midColor, _bottomColor],
      const <double>[0.0, 0.56, 1.0],
    );
  }

  @override
  void render(Canvas canvas) {
    _ensureSkyShader();
    canvas.drawRect(
      Rect.fromLTWH(0, 0, worldWidth + 4, GameConfig.playableHeight + 4),
      _skyPaint,
    );

    if (_starAlpha > 0.02) {
      _renderStars(canvas);
    }
    if (_sunAlpha > 0.02) {
      _renderSun(canvas);
    }
    if (_moonAlpha > 0.02) {
      _renderMoon(canvas);
    }

    _renderClouds(canvas);
    _renderHills(canvas);
  }

  void _renderStars(Canvas canvas) {
    for (var i = 0; i < _stars.length; i++) {
      final star = _stars[i];
      final twinkle =
          0.58 + 0.42 * math.sin(_twinkleClock * star.speed + star.phase);
      final alpha = (_starAlpha * twinkle).clamp(0.0, 1.0);
      if (alpha <= 0.02) continue;
      _starPaint.color = Color.fromRGBO(255, 250, 224, alpha);
      canvas.drawCircle(
        Offset(star.xFraction * worldWidth, star.y),
        star.radius,
        _starPaint,
      );
    }
  }

  void _renderSun(Canvas canvas) {
    // Arc Sun smoothly across Morning -> Daytime -> Sunset.
    final p = cycleProgress;
    final dayArc = ((p + 0.10) / 0.72).clamp(0.0, 1.0);
    final sunX = worldWidth * (0.20 + dayArc * 0.62);
    final sunY = 235.0 - math.sin(dayArc * math.pi) * 140.0;

    final warmCore = Color.lerp(
      const Color(0xFFFFE57F),
      const Color(0xFFFF8F3F),
      (p * 1.7).clamp(0.0, 1.0),
    )!;

    _sunGlowPaint.color = warmCore.withValues(alpha: 0.24 * _sunAlpha);
    _sunCorePaint.color = warmCore.withValues(alpha: 0.94 * _sunAlpha);

    final center = Offset(sunX, sunY);
    canvas.drawCircle(center, 58, _sunGlowPaint);
    canvas.drawCircle(center, 31, _sunCorePaint);
  }

  void _renderMoon(Canvas canvas) {
    final p = cycleProgress;
    final nightArc = ((p - 0.50) / 0.50).clamp(0.0, 1.0);
    final moonX = worldWidth * (0.18 + nightArc * 0.64);
    final moonY = 225.0 - math.sin(nightArc * math.pi) * 135.0;

    _moonGlowPaint.color =
        const Color(0xFFBFD7FF).withValues(alpha: 0.20 * _moonAlpha);
    _moonCorePaint.color =
        const Color(0xFFF3F6FF).withValues(alpha: 0.95 * _moonAlpha);
    _moonCraterPaint.color =
        const Color(0xFFC8D7EE).withValues(alpha: 0.55 * _moonAlpha);

    final center = Offset(moonX, moonY);
    canvas.drawCircle(center, 46, _moonGlowPaint);
    canvas.drawCircle(center, 24, _moonCorePaint);
    canvas.drawCircle(center.translate(-6, -5), 4.5, _moonCraterPaint);
    canvas.drawCircle(center.translate(7, 5), 3.2, _moonCraterPaint);
    canvas.drawCircle(center.translate(5, -7), 2.3, _moonCraterPaint);
  }

  void _renderClouds(Canvas canvas) {
    _cloudPaint.color = _cloudColor.withValues(alpha: _cloudAlpha);
    for (var i = 0; i < _clouds.length; i++) {
      final c = _clouds[i];
      if (c.x < -120 || c.x > worldWidth + 120) continue;
      final r = 22.0 * c.scale;
      canvas.drawCircle(Offset(c.x, c.y), r, _cloudPaint);
      canvas.drawCircle(Offset(c.x + r * 0.95, c.y + 4), r * 0.78, _cloudPaint);
      canvas.drawCircle(
        Offset(c.x - r * 0.92, c.y + 5),
        r * 0.74,
        _cloudPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(c.x - r * 1.45, c.y, r * 2.9, r * 0.96),
          Radius.circular(r * 0.5),
        ),
        _cloudPaint,
      );
    }
  }

  void _renderHills(Canvas canvas) {
    _farHillPaint.color = _farHillColor;
    _nearHillPaint.color = _nearHillColor;

    final copies = (worldWidth / _hillTileWidth).ceil() + 2;
    for (var i = 0; i < copies; i++) {
      final farX = i * _hillTileWidth - _farHillOffset;
      canvas.save();
      canvas.translate(farX, 0);
      canvas.drawPath(_farHillPath, _farHillPaint);
      canvas.restore();
    }

    for (var i = 0; i < copies; i++) {
      final nearX = i * _hillTileWidth - _nearHillOffset;
      canvas.save();
      canvas.translate(nearX, 0);
      canvas.drawPath(_nearHillPath, _nearHillPaint);
      canvas.restore();
    }
  }
}
