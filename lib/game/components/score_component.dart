import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart'
    show FontWeight, Shadow, TextAlign, TextDirection, TextPainter, TextSpan, TextStyle;
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';

/// Pre-laid-out popup label avoiding expensive `canvas.saveLayer` and per-frame
/// text layout overhead during active flight.
class _PopupLabelSteps {
  _PopupLabelSteps(String label, {required bool isRecord})
      : painters = List<TextPainter>.generate(
          6,
          (step) {
            final alpha = (step + 1) / 6.0;
            final baseColor = isRecord
                ? AppColors.sunnyYellow
                : const Color(0xFFFFFFFF);
            return TextPainter(
              text: TextSpan(
                text: label,
                style: TextStyle(
                  fontFamily: AppTextStyles.fontFamily,
                  fontSize: isRecord ? 20 : 22,
                  fontWeight: FontWeight.w700,
                  color: baseColor.withValues(alpha: alpha),
                  shadows: [
                    Shadow(
                      color: AppColors.inkOutline.withValues(alpha: alpha),
                      offset: const Offset(0, 2.5),
                      blurRadius: 0,
                    ),
                  ],
                ),
              ),
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
            )..layout();
          },
          growable: false,
        );

  final List<TextPainter> painters;

  void paintAt(Canvas canvas, double x, double y, double opacity) {
    final step = ((opacity.clamp(0.0, 1.0) * 5.99).floor()).clamp(0, 5);
    final tp = painters[step];
    tp.paint(canvas, Offset(x - tp.width * 0.5, y - tp.height * 0.5));
  }
}

class _ScorePopupSlot {
  bool active = false;
  double x = 0;
  double y = 0;
  double elapsed = 0;
  bool isRecord = false;
  _PopupLabelSteps? cachedSteps;
}

/// Zero-allocation pooled world-space score & "+1" popup layer without saveLayer.
class PooledScorePopupLayer extends Component {
  PooledScorePopupLayer({int capacity = 16})
      : _slots = List<_ScorePopupSlot>.generate(
          capacity,
          (_) => _ScorePopupSlot(),
          growable: false,
        );

  static const double _duration = 0.72;
  final List<_ScorePopupSlot> _slots;
  int _activeCount = 0;

  bool get hasActivePopups => _activeCount > 0;

  final _PopupLabelSteps _pointSteps = _PopupLabelSteps('+1', isRecord: false);
  final _PopupLabelSteps _coinSteps = _PopupLabelSteps('+1', isRecord: true);
  final _PopupLabelSteps _coin5Steps = _PopupLabelSteps('+5', isRecord: true);
  final _PopupLabelSteps _streak15Steps =
      _PopupLabelSteps('+15 BONUS!', isRecord: true);
  final _PopupLabelSteps _recordSteps =
      _PopupLabelSteps('NEW BEST!', isRecord: true);
  final Map<String, _PopupLabelSteps> _extraLabelCache = {};

  void spawn({
    required double x,
    required double y,
    required String label,
    bool isRecord = false,
  }) {
    _ScorePopupSlot? target;
    for (var i = 0; i < _slots.length; i++) {
      if (!_slots[i].active) {
        target = _slots[i];
        break;
      }
    }
    target ??= _slots[0];
    if (!target.active) {
      _activeCount++;
    }

    target.active = true;
    target.x = x;
    target.y = y;
    target.elapsed = 0.0;
    target.isRecord = isRecord;
    if (label == 'NEW BEST!') {
      target.cachedSteps = _recordSteps;
    } else if (label == '+5') {
      target.cachedSteps = _coin5Steps;
    } else if (label == '+15 BONUS!') {
      target.cachedSteps = _streak15Steps;
    } else if (label == '+1') {
      target.cachedSteps = isRecord ? _coinSteps : _pointSteps;
    } else {
      final cacheKey = '${isRecord ? 'R' : 'P'}_$label';
      target.cachedSteps = _extraLabelCache.putIfAbsent(
        cacheKey,
        () => _PopupLabelSteps(label, isRecord: isRecord),
      );
    }
  }

  void clear() {
    if (_activeCount == 0) return;
    for (var i = 0; i < _slots.length; i++) {
      _slots[i].active = false;
    }
    _activeCount = 0;
  }

  @override
  void update(double dt) {
    if (_activeCount == 0) return;
    final clampedDt = dt.clamp(0.0, 0.05);
    for (var i = 0; i < _slots.length; i++) {
      final slot = _slots[i];
      if (!slot.active) continue;
      slot.elapsed += clampedDt;
      slot.y -= 52.0 * clampedDt;
      if (slot.elapsed >= _duration) {
        slot.active = false;
        _activeCount--;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    if (_activeCount == 0) return;
    for (var i = 0; i < _slots.length; i++) {
      final slot = _slots[i];
      if (!slot.active || slot.cachedSteps == null) continue;
      final progress = (slot.elapsed / _duration).clamp(0.0, 1.0);
      final opacity = progress < 0.2
          ? (progress / 0.2)
          : (1.0 - (progress - 0.2) / 0.8).clamp(0.0, 1.0);
      slot.cachedSteps!.paintAt(canvas, slot.x, slot.y, opacity);
    }
  }
}

/// Legacy single popup kept compatible if constructed directly in external tests
/// (without `canvas.saveLayer` offscreen render-target cost).
class ScoreComponent extends PositionComponent {
  ScoreComponent({
    required Vector2 startPosition,
    required this.label,
    this.isRecord = false,
  }) : super(
          position: startPosition.clone(),
          anchor: Anchor.center,
        ) {
    _steps = _PopupLabelSteps(label, isRecord: isRecord);
  }

  final String label;
  final bool isRecord;
  late final _PopupLabelSteps _steps;

  double _elapsed = 0.0;
  static const double _duration = 0.72;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
    position.y -= 52.0 * dt;
    if (_elapsed >= _duration) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final progress = (_elapsed / _duration).clamp(0.0, 1.0);
    final opacity = progress < 0.2
        ? (progress / 0.2)
        : (1.0 - (progress - 0.2) / 0.8).clamp(0.0, 1.0);
    final scale = progress < 0.18
        ? 0.8 + (progress / 0.18) * 0.35
        : 1.15 - progress * 0.15;

    canvas.save();
    canvas.scale(scale, scale);
    _steps.paintAt(canvas, 0, 0, opacity);
    canvas.restore();
  }
}
