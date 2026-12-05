import 'package:flutter/services.dart';

/// Tactile haptic feedback helper guarded by preferences, platform safety, and
/// a lightweight throttle so rapid taps never congest Android VibratorService IPC.
class HapticService {
  HapticService._();

  static DateTime _lastLightAt = DateTime.fromMillisecondsSinceEpoch(0);
  static DateTime _lastSelectionAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const int _minIntervalMs = 90;

  static Future<void> light({required bool enabled}) async {
    if (!enabled) return;
    final now = DateTime.now();
    if (now.difference(_lastLightAt).inMilliseconds < _minIntervalMs) return;
    _lastLightAt = now;
    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  static Future<void> selection({required bool enabled}) async {
    if (!enabled) return;
    final now = DateTime.now();
    if (now.difference(_lastSelectionAt).inMilliseconds < _minIntervalMs) {
      return;
    }
    _lastSelectionAt = now;
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {}
  }

  static Future<void> heavy({required bool enabled}) async {
    if (!enabled) return;
    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {}
  }
}
