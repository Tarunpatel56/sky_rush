import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/widgets/animated_bird_widget.dart';
import 'package:sky_rush/widgets/animated_logo.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Animated launch screen initializing local storage & audio cleanly before
/// transitioning to Home (never blocked by offline ad/store network calls).
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.splashDuration,
  });

  final Duration? splashDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;

  @override
  void initState() {
    super.initState();
    final delay = widget.splashDuration ?? AppConstants.splashDelay;
    _progressController = AnimationController(
      vsync: this,
      duration: delay,
    )..forward();

    unawaited(_bootstrap(delay));
  }

  Future<void> _bootstrap(Duration delay) async {
    Future<void> safeInit() async {
      if (!Get.isRegistered<SettingsController>()) return;
      try {
        await Get.find<SettingsController>()
            .initialize()
            .timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('Splash init timeout/fallback: $e');
      }
    }

    await Future.wait<void>([
      safeInit(),
      Future<void>.delayed(delay),
    ]);

    if (!mounted) return;
    final setupDone = Get.isRegistered<SettingsController>()
        ? Get.find<SettingsController>().hasCompletedPlayerSetup.value
        : true;
    Get.offNamed(setupDone ? AppRoutes.home : AppRoutes.playerSetup);
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkyBackdrop(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(flex: 2),
                  const AnimatedBirdWidget(size: 126, bobAmplitude: 12),
                  const SizedBox(height: 18),
                  const AnimatedLogo(),
                  const Spacer(flex: 2),
                  Container(
                    width: 220,
                    height: 20,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xCCFFFFFF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.inkOutline,
                        width: 2.5,
                      ),
                    ),
                    child: AnimatedBuilder(
                      animation: _progressController,
                      builder: (context, _) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor:
                                _progressController.value.clamp(0.08, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    AppColors.sunnyYellow,
                                    AppColors.goldenOrange,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'WARMING UP WINGS...',
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                      color: Colors.white,
                      shadows: [
                        Shadow(
                          color: Color(0x661B2440),
                          offset: Offset(0, 2),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
