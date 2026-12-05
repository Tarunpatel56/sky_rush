import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';

/// Animated Sky Rush arcade emblem with bobbing motion and twinkling stars.
class AnimatedLogo extends StatefulWidget {
  const AnimatedLogo({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  State<AnimatedLogo> createState() => _AnimatedLogoState();
}

class _AnimatedLogoState extends State<AnimatedLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _isRouteActive = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (isCurrent != _isRouteActive) {
      _isRouteActive = isCurrent;
      if (_isRouteActive) {
        if (!_controller.isAnimating) {
          _controller.repeat(reverse: true);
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
    final titleSize = widget.compact ? 38.0 : 48.0;
    final isRouteActive = _isRouteActive;

    final staticBadge = FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 22 : 28,
          vertical: widget.compact ? 8 : 12,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFFCA28),
              Color(0xFFFF8F1F),
            ],
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: AppColors.inkOutline,
            width: 3.5,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x551B2440),
              offset: Offset(0, 8),
              blurRadius: 0,
            ),
          ],
        ),
        child: Text(
          'SKY RUSH',
          style: AppTextStyles.displayTitle.copyWith(
            fontSize: titleSize,
            letterSpacing: 1.8,
          ),
        ),
      ),
    );

    return TickerMode(
      enabled: isRouteActive,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          child: staticBadge,
          builder: (context, cachedBadge) {
            final wave = math.sin(_controller.value * math.pi * 2);
            final scale = 1.0 + (_controller.value - 0.5) * 0.04;

            return Transform.translate(
              offset: Offset(0, wave * 4.5),
              child: Transform.scale(
                scale: scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: -24,
                          top: -6,
                          child: Transform.rotate(
                            angle: _controller.value * 1.4,
                            child: const Icon(
                              Icons.star_rounded,
                              color: AppColors.sunnyYellow,
                              size: 24,
                            ),
                          ),
                        ),
                        Positioned(
                          right: -22,
                          bottom: 4,
                          child: Transform.rotate(
                            angle: -_controller.value * 1.6,
                            child: const Icon(
                              Icons.auto_awesome,
                              color: Color(0xFFFFF5B8),
                              size: 22,
                            ),
                          ),
                        ),
                        cachedBadge!,
                      ],
                    ),
                    if (!widget.compact) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x40FFFFFF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0x88FFFFFF),
                            width: 1.5,
                          ),
                        ),
                        child: const Text(
                          'SOAR BEYOND THE CLOUDS',
                          style: TextStyle(
                            fontFamily: AppTextStyles.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
