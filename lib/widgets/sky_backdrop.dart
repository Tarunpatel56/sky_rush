import 'package:flutter/material.dart';
import 'package:sky_rush/core/constants/asset_paths.dart';
import 'package:sky_rush/core/theme/app_colors.dart';

/// Animated sky backdrop with glowing sun, drifting clouds, and scrolling grass
/// shared across Splash, Home, Settings, and How-to-Play screens.
/// Automatically pauses ticker updates when covered by GameplayScreen.
class SkyBackdrop extends StatefulWidget {
  const SkyBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<SkyBackdrop> createState() => _SkyBackdropState();
}

class _SkyBackdropState extends State<SkyBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _isRouteActive = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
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

  @override
  Widget build(BuildContext context) {
    final isRouteActive = _isRouteActive;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.skyTop,
            AppColors.skyMid,
            AppColors.skyBottom,
          ],
          stops: [0.0, 0.58, 1.0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Soft sun halo in top right
          Positioned(
            right: -12,
            top: 24,
            child: IgnorePointer(
              child: Image.asset(
                AssetPaths.sunGlowFull,
                width: 150,
                height: 150,
                errorBuilder: (_, _, _) => Container(
                  width: 120,
                  height: 120,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0x44FFF4A8),
                  ),
                ),
              ),
            ),
          ),

          // Background animated scenery paused when route is covered
          Positioned.fill(
            child: IgnorePointer(
              child: TickerMode(
                enabled: isRouteActive,
                child: RepaintBoundary(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;

                      final cloud1Widget = Image.asset(
                        AssetPaths.cloud1Full,
                        width: 145,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      );
                      final cloud2Widget = Image.asset(
                        AssetPaths.cloud2Full,
                        width: 175,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      );
                      final cloud3Widget = Image.asset(
                        AssetPaths.cloud3Full,
                        width: 120,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      );
                      final hillsNearWidget = Positioned(
                        left: 0,
                        right: 0,
                        bottom: 48,
                        child: Image.asset(
                          AssetPaths.bgHillsNearFull,
                          height: 105,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      );
                      final groundStripChild = SizedBox(
                        width: width + 120,
                        height: 54,
                        child: Image.asset(
                          AssetPaths.groundTileFull,
                          repeat: ImageRepeat.repeatX,
                          fit: BoxFit.fitHeight,
                          alignment: Alignment.topLeft,
                          errorBuilder: (_, _, _) => Container(
                            color: AppColors.grassTop,
                          ),
                        ),
                      );

                      double cloudX(
                        double startFrac,
                        double speedMul,
                        double cw,
                        double t,
                      ) {
                        final travel = width + cw + 60;
                        final pos =
                            ((startFrac * travel) - (t * speedMul * travel)) %
                                travel;
                        return (pos < 0 ? pos + travel : pos) - cw;
                      }

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned(
                            top: 68,
                            left: 0,
                            child: AnimatedBuilder(
                              animation: _controller,
                              child: cloud1Widget,
                              builder: (_, child) => Transform.translate(
                                offset: Offset(
                                  cloudX(0.25, 1.0, 145, _controller.value),
                                  0,
                                ),
                                child: child,
                              ),
                            ),
                          ),
                          Positioned(
                            top: 158,
                            left: 0,
                            child: AnimatedBuilder(
                              animation: _controller,
                              child: cloud2Widget,
                              builder: (_, child) => Transform.translate(
                                offset: Offset(
                                  cloudX(0.78, 1.4, 175, _controller.value),
                                  0,
                                ),
                                child: child,
                              ),
                            ),
                          ),
                          Positioned(
                            top: 245,
                            left: 0,
                            child: AnimatedBuilder(
                              animation: _controller,
                              child: cloud3Widget,
                              builder: (_, child) => Transform.translate(
                                offset: Offset(
                                  cloudX(0.52, 0.85, 120, _controller.value),
                                  0,
                                ),
                                child: child,
                              ),
                            ),
                          ),
                          hillsNearWidget,
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 54,
                            child: ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.topLeft,
                                maxWidth: width + 120,
                                maxHeight: 54,
                                child: AnimatedBuilder(
                                  animation: _controller,
                                  child: groundStripChild,
                                  builder: (_, child) => Transform.translate(
                                    offset: Offset(
                                      -((_controller.value * 432) % 108),
                                      0,
                                    ),
                                    child: child,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),

          // Screen content
          widget.child,
        ],
      ),
    );
  }
}
