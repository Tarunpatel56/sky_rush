import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/data/models/bird_skin_data.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';

/// Animated flapping & gently floating Sky Rush bird preview widget supporting
/// all skins with RepaintBoundary isolation and paused off-route ticker.
class AnimatedBirdWidget extends StatefulWidget {
  const AnimatedBirdWidget({
    super.key,
    this.size = 96,
    this.bobAmplitude = 9,
    this.skin,
  });

  final double size;
  final double bobAmplitude;
  final BirdSkinData? skin;

  @override
  State<AnimatedBirdWidget> createState() => _AnimatedBirdWidgetState();
}

class _AnimatedBirdWidgetState extends State<AnimatedBirdWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _isRouteActive = true;
  String? _cachedSkinId;
  double? _cachedSize;
  List<Widget> _cachedFrames = const [];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (isCurrent != _isRouteActive) {
      _isRouteActive = isCurrent;
      if (_isRouteActive) {
        if (!_controller.isAnimating) {
          _controller.repeat();
        }
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  BirdSkinData _resolveSkin() {
    if (widget.skin != null) return widget.skin!;
    if (Get.isRegistered<BirdSkinManager>()) {
      return Get.find<BirdSkinManager>().selectedSkin;
    }
    return BirdSkinCatalog.allSkins.first;
  }

  List<Widget> _framesFor(BirdSkinData activeSkin) {
    if (_cachedSkinId == activeSkin.id &&
        _cachedSize == widget.size &&
        _cachedFrames.isNotEmpty) {
      return _cachedFrames;
    }
    final paths = [
      activeSkin.fullUp,
      activeSkin.fullMid,
      activeSkin.fullDown,
      activeSkin.fullMid,
    ];
    _cachedSkinId = activeSkin.id;
    _cachedSize = widget.size;
    _cachedFrames = [
      for (final path in paths)
        Image.asset(
          path,
          width: widget.size,
          height: widget.size * 0.84,
          cacheWidth: 160,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Icon(
            Icons.flutter_dash_rounded,
            size: widget.size * 0.75,
            color: activeSkin.accentColor,
          ),
        ),
    ];
    return _cachedFrames;
  }

  @override
  Widget build(BuildContext context) {
    final isRouteActive = _isRouteActive;

    Widget buildAnimated(BirdSkinData activeSkin) {
      final frameWidgets = _framesFor(activeSkin);

      return TickerMode(
        enabled: isRouteActive,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = _controller.value;
              final offsetY = math.sin(t * math.pi * 2) * widget.bobAmplitude;
              final tilt = math.cos(t * math.pi * 2) * 0.08;
              final stepsPerCycle =
                  (8 * activeSkin.wingBeatMultiplier).round().clamp(6, 12);
              final frameIndex =
                  ((t * stepsPerCycle).floor()) % frameWidgets.length;

              return Transform.translate(
                offset: Offset(0, offsetY),
                child: Transform.rotate(
                  angle: tilt,
                  child: frameWidgets[frameIndex],
                ),
              );
            },
          ),
        ),
      );
    }

    if (widget.skin == null && Get.isRegistered<BirdSkinManager>()) {
      return Obx(() => buildAnimated(_resolveSkin()));
    }
    return buildAnimated(_resolveSkin());
  }
}
