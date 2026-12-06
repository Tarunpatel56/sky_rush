import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:sky_rush/core/constants/game_config.dart';

/// Atmospheric weather states cycling gently during flight.
enum WeatherType {
  clear,
  cloudy,
  lightRain,
  thunderstorm,
  lightSnow,
}

class _WeatherParticle {
  bool active = false;
  double x = 0.0;
  double y = 0.0;
  double vx = 0.0;
  double vy = 0.0;
  double length = 10.0;
  double size = 2.2;
  double phase = 0.0;
  double alpha = 0.4;
}

class _CloudWisp {
  _CloudWisp({
    required this.x,
    required this.y,
    required this.width,
    required this.speedFactor,
  });

  double x;
  double y;
  double width;
  double speedFactor;
}

/// Pooled atmospheric weather overlay positioned strictly BEHIND obstacles,
/// coins, and the player bird (`priority = 1`) so gameplay readability never drops.
///
/// Uses a fixed pre-allocated particle buffer (`poolCapacity = 84`) and reusable
/// paints so 60 FPS Android performance stays clean with zero per-frame allocations.
class WeatherLayer extends Component {
  WeatherLayer({
    required this.worldWidth,
    bool enabled = true,
    math.Random? random,
  })  : _isEnabled = enabled,
        _rng = random ?? math.Random(1337) {
    _particles = List<_WeatherParticle>.generate(
      poolCapacity,
      (_) => _WeatherParticle(),
      growable: false,
    );
    _wisps = List<_CloudWisp>.generate(
      6,
      (i) => _CloudWisp(
        x: i * 145.0,
        y: 64.0 + (i % 3) * 52.0,
        width: 96.0 + (i % 3) * 32.0,
        speedFactor: 0.16 + (i % 3) * 0.05,
      ),
      growable: false,
    );
  }

  static const int poolCapacity = 84;
  static const double _phaseDurationSeconds = 26.0;

  double worldWidth;
  bool _isEnabled;
  double _scrollSpeed = GameConfig.baseScrollSpeed;
  bool _frozen = false;

  final math.Random _rng;
  late final List<_WeatherParticle> _particles;
  late final List<_CloudWisp> _wisps;

  int _weatherIndex = 0;
  double _phaseElapsed = 0.0;
  double _weatherClock = 0.0;
  double _nextLightningIn = 5.5;
  double _lightningAlpha = 0.0;

  // Reused paints (zero allocations during render).
  final Paint _rainPaint = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.4;
  final Paint _snowPaint = Paint();
  final Paint _wispPaint = Paint();
  final Paint _lightningPaint = Paint();

  static const List<WeatherType> _sequence = <WeatherType>[
    WeatherType.clear,
    WeatherType.cloudy,
    WeatherType.lightRain,
    WeatherType.thunderstorm,
    WeatherType.lightSnow,
  ];

  bool get enabled => _isEnabled;
  WeatherType get currentWeather =>
      _isEnabled ? _sequence[_weatherIndex] : WeatherType.clear;

  int get activeParticleCount {
    var count = 0;
    for (var i = 0; i < _particles.length; i++) {
      if (_particles[i].active) count++;
    }
    return count;
  }

  /// Toggles atmospheric weather; disabling resets particles cleanly without allocs.
  void setEnabled(bool value) {
    if (_isEnabled == value) return;
    _isEnabled = value;
    if (!value) {
      clearParticles();
    }
  }

  void setMotion({required double scrollSpeed, required bool frozen}) {
    _scrollSpeed = scrollSpeed;
    _frozen = frozen;
  }

  void updateWorldWidth(double width) {
    if (width > 0) {
      worldWidth = width;
    }
  }

  /// Advances weather directly for deterministic testing or scripted moments.
  void setWeatherForTest(WeatherType weather) {
    final idx = _sequence.indexOf(weather);
    _weatherIndex = idx >= 0 ? idx : 0;
    _phaseElapsed = 4.0;
  }

  void clearParticles() {
    _lightningAlpha = 0.0;
    for (var i = 0; i < _particles.length; i++) {
      _particles[i].active = false;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_isEnabled || _frozen || dt <= 0) return;

    _weatherClock += dt;
    _phaseElapsed += dt;
    if (_phaseElapsed >= _phaseDurationSeconds) {
      _phaseElapsed -= _phaseDurationSeconds;
      _weatherIndex = (_weatherIndex + 1) % _sequence.length;
    }

    final weather = currentWeather;

    // Gentle fade-in/fade-out intensity envelope near weather boundaries.
    final fadeIn = (_phaseElapsed / 3.0).clamp(0.0, 1.0);
    final fadeOut =
        ((_phaseDurationSeconds - _phaseElapsed) / 3.0).clamp(0.0, 1.0);
    final envelope = math.min(fadeIn, fadeOut);

    if (weather == WeatherType.cloudy ||
        weather == WeatherType.lightRain ||
        weather == WeatherType.thunderstorm) {
      final wispWrap = math.max(worldWidth, 450.0) + 140.0;
      for (var i = 0; i < _wisps.length; i++) {
        final w = _wisps[i];
        w.x -= (_scrollSpeed * w.speedFactor + 14.0) * dt;
        if (w.x < -w.width - 20.0) {
          w.x = wispWrap + (i % 3) * 38.0;
        }
      }
    }

    if (weather == WeatherType.thunderstorm) {
      _nextLightningIn -= dt;
      if (_nextLightningIn <= 0) {
        _lightningAlpha = 0.22;
        _nextLightningIn = 4.5 + _rng.nextDouble() * 4.5;
      }
    }
    if (_lightningAlpha > 0.0) {
      _lightningAlpha = math.max(0.0, _lightningAlpha - dt * 0.72);
    }

    final targetActive = switch (weather) {
      WeatherType.clear => 0,
      WeatherType.cloudy => 0,
      WeatherType.lightRain => (42 * envelope).round(),
      WeatherType.thunderstorm => (76 * envelope).round(),
      WeatherType.lightSnow => (46 * envelope).round(),
    };

    final maxY = GameConfig.playableHeight + 12.0;
    final wrapWidth = math.max(worldWidth, 420.0);

    var currentlyActive = 0;
    for (var i = 0; i < _particles.length; i++) {
      final p = _particles[i];
      if (!p.active) continue;

      if (weather == WeatherType.clear || weather == WeatherType.cloudy) {
        p.active = false;
        continue;
      }

      if (weather == WeatherType.lightSnow) {
        p.x += (p.vx + math.sin(_weatherClock * 1.9 + p.phase) * 18.0) * dt;
      } else {
        p.x += p.vx * dt;
      }
      p.y += p.vy * dt;

      if (p.y > maxY || p.x < -40.0 || p.x > wrapWidth + 40.0) {
        p.active = false;
      } else {
        currentlyActive++;
      }
    }

    // Activate only up to targetActive particles using existing pool slots.
    if (currentlyActive < targetActive) {
      var needed = targetActive - currentlyActive;
      for (var i = 0; i < _particles.length && needed > 0; i++) {
        final p = _particles[i];
        if (p.active) continue;
        _spawnParticle(p, weather, wrapWidth);
        needed--;
      }
    }
  }

  void _spawnParticle(
    _WeatherParticle p,
    WeatherType weather,
    double wrapWidth,
  ) {
    p.active = true;
    p.x = _rng.nextDouble() * (wrapWidth + 60.0) - 20.0;
    p.y = -14.0 - _rng.nextDouble() * 48.0;
    p.phase = _rng.nextDouble() * math.pi * 2.0;

    if (weather == WeatherType.lightSnow) {
      p.vx = -12.0 - _rng.nextDouble() * 14.0;
      p.vy = 54.0 + _rng.nextDouble() * 38.0;
      p.size = 1.6 + _rng.nextDouble() * 1.9;
      p.alpha = 0.45 + _rng.nextDouble() * 0.30;
    } else if (weather == WeatherType.thunderstorm) {
      p.vx = -92.0 - _rng.nextDouble() * 45.0;
      p.vy = 470.0 + _rng.nextDouble() * 140.0;
      p.length = 12.0 + _rng.nextDouble() * 8.0;
      p.alpha = 0.28 + _rng.nextDouble() * 0.20;
    } else {
      // Light rain
      p.vx = -48.0 - _rng.nextDouble() * 24.0;
      p.vy = 350.0 + _rng.nextDouble() * 90.0;
      p.length = 9.0 + _rng.nextDouble() * 6.0;
      p.alpha = 0.22 + _rng.nextDouble() * 0.16;
    }
  }

  @override
  void render(Canvas canvas) {
    if (!_isEnabled) return;

    final weather = currentWeather;

    // Subtle lightning wash behind foreground gameplay objects.
    if (_lightningAlpha > 0.005) {
      _lightningPaint.color =
          Color.fromRGBO(228, 240, 255, _lightningAlpha.clamp(0.0, 0.24));
      canvas.drawRect(
        Rect.fromLTWH(0, 0, worldWidth + 4, GameConfig.playableHeight + 4),
        _lightningPaint,
      );
    }

    if (weather == WeatherType.cloudy ||
        weather == WeatherType.lightRain ||
        weather == WeatherType.thunderstorm) {
      final wispAlpha = weather == WeatherType.cloudy ? 0.18 : 0.14;
      _wispPaint.color = Color.fromRGBO(236, 244, 255, wispAlpha);
      for (var i = 0; i < _wisps.length; i++) {
        final w = _wisps[i];
        if (w.x > worldWidth + 40 || w.x + w.width < -40) continue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w.x, w.y, w.width, 18.0),
            const Radius.circular(9.0),
          ),
          _wispPaint,
        );
      }
    }

    if (weather == WeatherType.lightSnow) {
      for (var i = 0; i < _particles.length; i++) {
        final p = _particles[i];
        if (!p.active) continue;
        _snowPaint.color = Color.fromRGBO(255, 255, 255, p.alpha);
        canvas.drawCircle(Offset(p.x, p.y), p.size, _snowPaint);
      }
      return;
    }

    if (weather == WeatherType.lightRain ||
        weather == WeatherType.thunderstorm) {
      final dxFactor = weather == WeatherType.thunderstorm ? -0.19 : -0.14;
      for (var i = 0; i < _particles.length; i++) {
        final p = _particles[i];
        if (!p.active) continue;
        _rainPaint.color = Color.fromRGBO(210, 236, 255, p.alpha);
        final endX = p.x + p.length * dxFactor;
        final endY = p.y + p.length;
        canvas.drawLine(
          Offset(p.x, p.y),
          Offset(endX, endY),
          _rainPaint,
        );
      }
    }
  }
}
