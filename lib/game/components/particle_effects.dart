import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/particles.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';

class _ParticleSlot {
  bool active = false;
  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;
  double ax = 0;
  double ay = 0;
  double elapsed = 0;
  double lifespan = 0.4;
  double radius = 3.0;
  double endScale = 0.05;
  Paint? paint;
}

/// Single pooled ring-buffer particle renderer eliminating Flame component
/// mount/unmount churn and heap allocations during flaps, coins, and collisions.
class PooledParticleLayer extends Component {
  PooledParticleLayer({int capacity = 160})
      : _slots = List<_ParticleSlot>.generate(
          capacity,
          (_) => _ParticleSlot(),
          growable: false,
        );

  final List<_ParticleSlot> _slots;
  final math.Random _rng = math.Random();
  int _cursor = 0;
  int _activeCount = 0;

  bool get hasActiveParticles => _activeCount > 0;

  void clear() {
    if (_activeCount == 0) return;
    for (var i = 0; i < _slots.length; i++) {
      _slots[i].active = false;
    }
    _activeCount = 0;
  }

  void _spawnOne({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double ax,
    required double ay,
    required double lifespan,
    required double radius,
    required double endScale,
    required Paint paint,
  }) {
    _ParticleSlot slot = _slots[_cursor];
    for (var probe = 0; probe < _slots.length; probe++) {
      final candidate = _slots[(_cursor + probe) % _slots.length];
      if (!candidate.active) {
        slot = candidate;
        _cursor = (_cursor + probe + 1) % _slots.length;
        break;
      }
    }
    if (slot.active) {
      _cursor = (_cursor + 1) % _slots.length;
    } else {
      _activeCount++;
    }

    slot
      ..active = true
      ..x = x
      ..y = y
      ..vx = vx
      ..vy = vy
      ..ax = ax
      ..ay = ay
      ..elapsed = 0.0
      ..lifespan = lifespan
      ..radius = radius
      ..endScale = endScale
      ..paint = paint;
  }

  void emitFlapBurst(
    double originX,
    double originY, {
    BirdTrailStyle trailStyle = BirdTrailStyle.airPuff,
  }) {
    final paints = ParticleEffects._paintsForTrail(trailStyle);
    final count = (trailStyle == BirdTrailStyle.rainbowPrism ||
            trailStyle == BirdTrailStyle.phoenixBlaze ||
            trailStyle == BirdTrailStyle.galaxyDust)
        ? 7
        : 5;
    final isUpwardEmber = trailStyle == BirdTrailStyle.fireEmber ||
        trailStyle == BirdTrailStyle.dragonFlame ||
        trailStyle == BirdTrailStyle.lavaMagma ||
        trailStyle == BirdTrailStyle.phoenixBlaze;

    for (var i = 0; i < count; i++) {
      _spawnOne(
        x: originX - 14.0,
        y: originY + 8.0,
        vx: -55.0 - _rng.nextDouble() * 58.0,
        vy: (isUpwardEmber ? -22.0 : 22.0) + (_rng.nextDouble() - 0.5) * 44.0,
        ax: 0,
        ay: isUpwardEmber ? -40 : 45,
        lifespan: 0.36,
        radius: 3.0 + _rng.nextDouble() * 2.8,
        endScale: 0.08,
        paint: paints[i % paints.length],
      );
    }
  }

  void emitCoinPickupBurst(double originX, double originY) {
    final palette = ParticleEffects._coinPalette;
    for (var i = 0; i < 9; i++) {
      final angle = (i / 9) * math.pi * 2 + _rng.nextDouble() * 0.3;
      final mag = 60.0 + _rng.nextDouble() * 60.0;
      _spawnOne(
        x: originX,
        y: originY,
        vx: math.cos(angle) * mag,
        vy: math.sin(angle) * mag - 25.0,
        ax: 0,
        ay: 140,
        lifespan: 0.38,
        radius: 3.4,
        endScale: 0.0,
        paint: palette[i % palette.length],
      );
    }
  }

  void emitScoreSparkle(
    double originX,
    double originY, {
    bool celebratory = false,
  }) {
    final palette = celebratory
        ? ParticleEffects._celebratoryPalette
        : ParticleEffects._scorePalette;
    final count = celebratory ? 18 : 8;
    final life = celebratory ? 0.72 : 0.44;
    final radius = celebratory ? 4.4 : 3.2;

    for (var i = 0; i < count; i++) {
      final angle = -math.pi + _rng.nextDouble() * math.pi * 2;
      final mag = (celebratory ? 90.0 : 55.0) + _rng.nextDouble() * 85.0;
      _spawnOne(
        x: originX,
        y: originY,
        vx: math.cos(angle) * mag,
        vy: math.sin(angle) * mag - 40.0,
        ax: 0,
        ay: 220,
        lifespan: life,
        radius: radius,
        endScale: 0.0,
        paint: palette[i % palette.length],
      );
    }
  }

  void emitReviveBurst(double originX, double originY) {
    final palette = ParticleEffects._revivePalette;
    for (var i = 0; i < 16; i++) {
      final angle = (i / 16) * math.pi * 2;
      const mag = 110.0;
      _spawnOne(
        x: originX,
        y: originY,
        vx: math.cos(angle) * mag,
        vy: math.sin(angle) * mag,
        ax: 0,
        ay: -60,
        lifespan: 0.60,
        radius: 4.0,
        endScale: 0.0,
        paint: palette[i % palette.length],
      );
    }
  }

  void emitCollisionBurst(double originX, double originY) {
    final palette = ParticleEffects._collisionPalette;
    for (var i = 0; i < 16; i++) {
      final angle = (i / 16) * math.pi * 2 + _rng.nextDouble() * 0.25;
      final mag = 95.0 + _rng.nextDouble() * 120.0;
      _spawnOne(
        x: originX,
        y: originY,
        vx: math.cos(angle) * mag,
        vy: math.sin(angle) * mag - 45.0,
        ax: 0,
        ay: 380,
        lifespan: 0.58,
        radius: 3.6 + _rng.nextDouble() * 2.5,
        endScale: 0.0,
        paint: palette[i % palette.length],
      );
    }
  }

  @override
  void update(double dt) {
    if (_activeCount == 0) return;
    final clampedDt = dt.clamp(0.0, 0.05);
    for (var i = 0; i < _slots.length; i++) {
      final s = _slots[i];
      if (!s.active) continue;
      s.elapsed += clampedDt;
      if (s.elapsed >= s.lifespan) {
        s.active = false;
        _activeCount--;
        continue;
      }
      s.vx += s.ax * clampedDt;
      s.vy += s.ay * clampedDt;
      s.x += s.vx * clampedDt;
      s.y += s.vy * clampedDt;
    }
  }

  @override
  void render(Canvas canvas) {
    if (_activeCount == 0) return;
    for (var i = 0; i < _slots.length; i++) {
      final s = _slots[i];
      if (!s.active || s.paint == null) continue;
      final t = (s.elapsed / s.lifespan).clamp(0.0, 1.0);
      final r = s.radius * (1.0 - (1.0 - s.endScale) * t);
      if (r > 0.2) {
        canvas.drawCircle(Offset(s.x, s.y), r, s.paint!);
      }
    }
  }
}

/// Pre-allocated paint palettes & legacy Flame particle factory compatibility.
class ParticleEffects {
  ParticleEffects._();

  static final math.Random _rng = math.Random();

  static final Paint _puffPaint = Paint()..color = const Color(0xCCFFFFFF);
  static final Paint _goldPaint = Paint()..color = AppColors.sunnyYellow;
  static final Paint _orangePaint = Paint()..color = AppColors.goldenOrange;
  static final Paint _skyPaint = Paint()..color = AppColors.skyBlue;
  static final Paint _coralPaint = Paint()..color = AppColors.coralRed;

  // Skin-specific pre-allocated particle paints
  static final Paint _neonCyan = Paint()..color = const Color(0xFF00F5E6);
  static final Paint _neonPink = Paint()..color = const Color(0xFFFF3AD6);
  static final Paint _fireRed = Paint()..color = const Color(0xFFFF5722);
  static final Paint _iceBlue = Paint()..color = const Color(0xFF9CE4FF);
  static final Paint _shadowViolet = Paint()..color = const Color(0xFF9D6BFF);
  static final Paint _shadowDark = Paint()..color = const Color(0xAA2C2246);
  static final Paint _mintPaint = Paint()..color = const Color(0xFF4AF6D6);
  static final Paint _galaxyIndigo = Paint()..color = const Color(0xFF7B4DFF);
  static final Paint _galaxyPink = Paint()..color = const Color(0xFFE854D6);
  static final Paint _emeraldGreen = Paint()..color = const Color(0xFF34D078);
  static final Paint _electricYellow = Paint()..color = const Color(0xFFFFEA3A);
  static final Paint _diamondWhite = Paint()..color = const Color(0xEEFFFFFF);
  static final Paint _crystalAmethyst = Paint()..color = const Color(0xFFA855F7);
  static final Paint _smokeGray = Paint()..color = const Color(0xBB4B5563);
  static final Paint _obsidianDark = Paint()..color = const Color(0xCC3B2322);

  static final List<Paint> _airPalette = [_puffPaint];
  static final List<Paint> _crimsonPalette = [_coralPaint, _puffPaint];
  static final List<Paint> _cobaltPalette = [_skyPaint, _puffPaint];
  static final List<Paint> _goldPalette = [_goldPaint, _puffPaint];
  static final List<Paint> _neonPalette = [_neonCyan, _neonPink];
  static final List<Paint> _firePalette = [_fireRed, _orangePaint, _goldPaint];
  static final List<Paint> _icePalette = [_iceBlue, _puffPaint];
  static final List<Paint> _robotPalette = [_mintPaint, _skyPaint];
  static final List<Paint> _rainbowPalette = [
    _coralPaint,
    _goldPaint,
    _mintPaint,
    _skyPaint,
    _neonPink,
  ];
  static final List<Paint> _shadowPalette = [_shadowViolet, _shadowDark];
  static final List<Paint> _galaxyPalette = [
    _galaxyIndigo,
    _galaxyPink,
    _goldPaint,
    _iceBlue,
  ];
  static final List<Paint> _dragonPalette = [
    _emeraldGreen,
    _fireRed,
    _orangePaint,
  ];
  static final List<Paint> _lightningPalette = [_electricYellow, _neonCyan];
  static final List<Paint> _diamondPalette = [_diamondWhite, _iceBlue];
  static final List<Paint> _crystalPalette = [_crystalAmethyst, _mintPaint];
  static final List<Paint> _piratePalette = [_coralPaint, _goldPaint, _smokeGray];
  static final List<Paint> _ninjaPalette = [_coralPaint, _smokeGray];
  static final List<Paint> _cyberPalette = [_neonPink, _neonCyan];
  static final List<Paint> _lavaPalette = [_fireRed, _goldPaint, _obsidianDark];
  static final List<Paint> _phoenixPalette = [
    _goldPaint,
    _fireRed,
    _orangePaint,
    _diamondWhite,
  ];

  static final List<Paint> _coinPalette = [_goldPaint, _orangePaint, _puffPaint];
  static final List<Paint> _scorePalette = [_goldPaint, _puffPaint];
  static final List<Paint> _celebratoryPalette = [
    _goldPaint,
    _orangePaint,
    _skyPaint,
    _coralPaint,
  ];
  static final List<Paint> _revivePalette = [_neonCyan, _goldPaint, _puffPaint];
  static final List<Paint> _collisionPalette = [
    _goldPaint,
    _orangePaint,
    _puffPaint,
    _skyPaint,
  ];

  static List<Paint> _paintsForTrail(BirdTrailStyle style) {
    switch (style) {
      case BirdTrailStyle.airPuff:
        return _airPalette;
      case BirdTrailStyle.crimsonFeather:
        return _crimsonPalette;
      case BirdTrailStyle.cobaltSpark:
        return _cobaltPalette;
      case BirdTrailStyle.goldShimmer:
        return _goldPalette;
      case BirdTrailStyle.neonPulse:
        return _neonPalette;
      case BirdTrailStyle.fireEmber:
        return _firePalette;
      case BirdTrailStyle.iceCrystal:
        return _icePalette;
      case BirdTrailStyle.robotJet:
        return _robotPalette;
      case BirdTrailStyle.rainbowPrism:
        return _rainbowPalette;
      case BirdTrailStyle.shadowWisp:
        return _shadowPalette;
      case BirdTrailStyle.galaxyDust:
        return _galaxyPalette;
      case BirdTrailStyle.dragonFlame:
        return _dragonPalette;
      case BirdTrailStyle.lightningArc:
        return _lightningPalette;
      case BirdTrailStyle.diamondGleam:
        return _diamondPalette;
      case BirdTrailStyle.crystalShard:
        return _crystalPalette;
      case BirdTrailStyle.piratePowder:
        return _piratePalette;
      case BirdTrailStyle.ninjaSmoke:
        return _ninjaPalette;
      case BirdTrailStyle.cyberPulse:
        return _cyberPalette;
      case BirdTrailStyle.lavaMagma:
        return _lavaPalette;
      case BirdTrailStyle.phoenixBlaze:
        return _phoenixPalette;
    }
  }

  /// Legacy component factory kept for direct callers/tests.
  static ParticleSystemComponent createFlapBurst(
    Vector2 origin, {
    BirdTrailStyle trailStyle = BirdTrailStyle.airPuff,
  }) {
    final paints = _paintsForTrail(trailStyle);
    final isUpwardEmber = trailStyle == BirdTrailStyle.fireEmber;

    return ParticleSystemComponent(
      position: origin.clone()..add(Vector2(-14, 8)),
      particle: Particle.generate(
        count: trailStyle == BirdTrailStyle.rainbowPrism ? 7 : 5,
        lifespan: 0.36,
        generator: (i) {
          final speed = Vector2(
            -55.0 - _rng.nextDouble() * 58.0,
            (isUpwardEmber ? -22.0 : 22.0) + (_rng.nextDouble() - 0.5) * 44.0,
          );
          final radius = 3.0 + _rng.nextDouble() * 2.8;
          return AcceleratedParticle(
            acceleration: Vector2(0, isUpwardEmber ? -40 : 45),
            speed: speed,
            child: ScalingParticle(
              to: 0.08,
              child: CircleParticle(
                radius: radius,
                paint: paints[i % paints.length],
              ),
            ),
          );
        },
      ),
    );
  }

  static ParticleSystemComponent createCoinPickupBurst(Vector2 origin) {
    return ParticleSystemComponent(
      position: origin.clone(),
      particle: Particle.generate(
        count: 9,
        lifespan: 0.38,
        generator: (i) {
          final angle = (i / 9) * math.pi * 2 + _rng.nextDouble() * 0.3;
          final mag = 60.0 + _rng.nextDouble() * 60.0;
          return AcceleratedParticle(
            acceleration: Vector2(0, 140),
            speed: Vector2(math.cos(angle) * mag, math.sin(angle) * mag - 25),
            child: ScalingParticle(
              to: 0.0,
              child: CircleParticle(
                radius: 3.4,
                paint: _coinPalette[i % _coinPalette.length],
              ),
            ),
          );
        },
      ),
    );
  }

  static ParticleSystemComponent createScoreSparkle(
    Vector2 origin, {
    bool celebratory = false,
  }) {
    final palette = celebratory ? _celebratoryPalette : _scorePalette;
    return ParticleSystemComponent(
      position: origin.clone(),
      particle: Particle.generate(
        count: celebratory ? 18 : 8,
        lifespan: celebratory ? 0.72 : 0.44,
        generator: (i) {
          final angle = -math.pi + _rng.nextDouble() * math.pi * 2;
          final mag = (celebratory ? 90.0 : 55.0) + _rng.nextDouble() * 85.0;
          final paint = palette[i % palette.length];
          return AcceleratedParticle(
            acceleration: Vector2(0, 220),
            speed: Vector2(math.cos(angle) * mag, math.sin(angle) * mag - 40),
            child: ScalingParticle(
              to: 0.0,
              child: CircleParticle(
                radius: celebratory ? 4.4 : 3.2,
                paint: paint,
              ),
            ),
          );
        },
      ),
    );
  }

  static ParticleSystemComponent createReviveBurst(Vector2 origin) {
    return ParticleSystemComponent(
      position: origin.clone(),
      particle: Particle.generate(
        count: 16,
        lifespan: 0.60,
        generator: (i) {
          final angle = (i / 16) * math.pi * 2;
          const mag = 110.0;
          return AcceleratedParticle(
            acceleration: Vector2(0, -60),
            speed: Vector2(math.cos(angle) * mag, math.sin(angle) * mag),
            child: ScalingParticle(
              to: 0.0,
              child: CircleParticle(
                radius: 4.0,
                paint: _revivePalette[i % _revivePalette.length],
              ),
            ),
          );
        },
      ),
    );
  }

  static ParticleSystemComponent createCollisionBurst(Vector2 origin) {
    return ParticleSystemComponent(
      position: origin.clone(),
      particle: Particle.generate(
        count: 16,
        lifespan: 0.58,
        generator: (i) {
          final angle = (i / 16) * math.pi * 2 + _rng.nextDouble() * 0.25;
          final mag = 95.0 + _rng.nextDouble() * 120.0;
          return AcceleratedParticle(
            acceleration: Vector2(0, 380),
            speed: Vector2(math.cos(angle) * mag, math.sin(angle) * mag - 45),
            child: ScalingParticle(
              to: 0.0,
              child: CircleParticle(
                radius: 3.6 + _rng.nextDouble() * 2.5,
                paint: _collisionPalette[i % _collisionPalette.length],
              ),
            ),
          );
        },
      ),
    );
  }
}
