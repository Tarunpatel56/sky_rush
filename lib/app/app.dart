import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/bindings.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/theme/app_theme.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/screens/bird_shop/bird_shop_screen.dart';
import 'package:sky_rush/screens/coin_shop/coin_shop_screen.dart';
import 'package:sky_rush/screens/game_over/game_over_overlay.dart';
import 'package:sky_rush/screens/gameplay/gameplay_screen.dart';
import 'package:sky_rush/screens/home/home_screen.dart';
import 'package:sky_rush/screens/how_to_play/how_to_play_screen.dart';
import 'package:sky_rush/screens/missions/missions_screen.dart';
import 'package:sky_rush/screens/settings/settings_screen.dart';
import 'package:sky_rush/screens/splash/splash_screen.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/transaction_manager.dart';

/// Root GetMaterialApp defining Sky Rush theme, dependency bindings, and routes,
/// plus low-memory cache trimming & lifecycle analytics flush hooks.
class SkyRushApp extends StatefulWidget {
  const SkyRushApp({
    super.key,
    this.storageService,
    this.audioManager,
    this.adBackend,
    this.iapBackend,
    this.purchaseVerifier,
    this.analyticsBackend,
    this.splashDuration,
    this.initialRoute = AppRoutes.splash,
  });

  final StorageService? storageService;
  final AudioManager? audioManager;
  final AdBackend? adBackend;
  final IapBackend? iapBackend;
  final PurchaseVerifier? purchaseVerifier;
  final AnalyticsBackend? analyticsBackend;
  final Duration? splashDuration;
  final String initialRoute;

  @override
  State<SkyRushApp> createState() => _SkyRushAppState();
}

class _SkyRushAppState extends State<SkyRushApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    // Release non-essential decoded image caches gracefully on low-RAM phones.
    PaintingBinding.instance.imageCache.clear();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (Get.isRegistered<AnalyticsManager>()) {
        Get.find<AnalyticsManager>().flush();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.themeData,
      initialBinding: AppBindings(
        storageService: widget.storageService,
        audioManager: widget.audioManager,
        adBackend: widget.adBackend,
        iapBackend: widget.iapBackend,
        purchaseVerifier: widget.purchaseVerifier,
        analyticsBackend: widget.analyticsBackend,
      ),
      initialRoute: widget.initialRoute,
      defaultTransition: Transition.fadeIn,
      transitionDuration: const Duration(milliseconds: 260),
      getPages: [
        GetPage<void>(
          name: AppRoutes.splash,
          page: () => SplashScreen(splashDuration: widget.splashDuration),
        ),
        GetPage<void>(
          name: AppRoutes.home,
          page: () => const HomeScreen(),
          transition: Transition.fadeIn,
        ),
        GetPage<void>(
          name: AppRoutes.gameplay,
          page: () => const GameplayScreen(),
          transition: Transition.fadeIn,
        ),
        GetPage<void>(
          name: AppRoutes.birdShop,
          page: () => const BirdShopScreen(),
          transition: Transition.rightToLeftWithFade,
        ),
        GetPage<void>(
          name: AppRoutes.coinShop,
          page: () => const CoinShopScreen(),
          transition: Transition.rightToLeftWithFade,
        ),
        GetPage<void>(
          name: AppRoutes.missions,
          page: () => const MissionsScreen(),
          transition: Transition.rightToLeftWithFade,
        ),
        GetPage<void>(
          name: AppRoutes.settings,
          page: () => const SettingsScreen(),
          transition: Transition.rightToLeftWithFade,
        ),
        GetPage<void>(
          name: AppRoutes.howToPlay,
          page: () => const HowToPlayScreen(),
          transition: Transition.rightToLeftWithFade,
        ),
        GetPage<void>(
          name: AppRoutes.gameOver,
          page: () => const GameOverScreen(),
          transition: Transition.fadeIn,
        ),
      ],
    );
  }
}
