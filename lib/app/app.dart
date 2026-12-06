import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/bindings.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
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
import 'package:sky_rush/screens/leaderboard/leaderboard_screen.dart';
import 'package:sky_rush/screens/missions/missions_screen.dart';
import 'package:sky_rush/screens/player_setup/player_setup_screen.dart';
import 'package:sky_rush/screens/settings/settings_screen.dart';
import 'package:sky_rush/screens/splash/splash_screen.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/leaderboard_service.dart';
import 'package:sky_rush/services/play_games_auth_service.dart';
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
    this.playGamesAuthBackend,
    this.playGamesLeaderboardBackend,
    this.splashDuration,
    this.initialRoute = AppRoutes.splash,
  });

  final StorageService? storageService;
  final AudioManager? audioManager;
  final AdBackend? adBackend;
  final IapBackend? iapBackend;
  final PurchaseVerifier? purchaseVerifier;
  final AnalyticsBackend? analyticsBackend;
  final PlayGamesAuthBackend? playGamesAuthBackend;
  final PlayGamesLeaderboardBackend? playGamesLeaderboardBackend;
  final Duration? splashDuration;
  final String initialRoute;

  @override
  State<SkyRushApp> createState() => _SkyRushAppState();
}

class _SkyRushAppState extends State<SkyRushApp> with WidgetsBindingObserver {
  bool _isInBackground = false;
  bool _resourcesDisposed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initialState = WidgetsBinding.instance.lifecycleState;
    if (initialState != null && initialState != AppLifecycleState.resumed) {
      _isInBackground = true;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeAppResources();
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    // Release non-essential decoded image caches gracefully on low-RAM phones.
    PaintingBinding.instance.imageCache.clear();
  }

  AudioManager? _resolveAudioManager() {
    if (widget.audioManager != null) return widget.audioManager;
    if (Get.isRegistered<AudioManager>()) return Get.find<AudioManager>();
    return null;
  }

  void _enterBackground() {
    if (_isInBackground) return;
    if (mounted) {
      setState(() => _isInBackground = true);
    } else {
      _isInBackground = true;
    }

    if (Get.isRegistered<AdManager>()) {
      Get.find<AdManager>().cancelPendingPreloads();
    }
    final audio = _resolveAudioManager();
    if (audio != null) {
      unawaited(audio.onAppBackgrounded());
    }
    if (Get.isRegistered<GameController>()) {
      unawaited(Get.find<GameController>().flushProgress());
    } else if (Get.isRegistered<AnalyticsManager>()) {
      unawaited(Get.find<AnalyticsManager>().flush());
    }
  }

  void _returnForeground() {
    if (_resourcesDisposed || !_isInBackground) return;
    if (mounted) {
      setState(() => _isInBackground = false);
    } else {
      _isInBackground = false;
    }

    final showingAd = Get.isRegistered<AdManager>() &&
        Get.find<AdManager>().isShowingFullScreenAd.value;
    final gameplayOpen = Get.isRegistered<GameController>() &&
        Get.find<GameController>().isGameplayScreenOpen.value;
    final gamePaused = gameplayOpen &&
        Get.find<GameController>().playState.value == GamePlayState.paused;
    final audio = _resolveAudioManager();
    final musicEnabled = Get.isRegistered<SettingsController>()
        ? Get.find<SettingsController>().musicEnabled.value
        : (audio?.isMusicEnabled ?? false);

    final allowBgmResume = !showingAd && !gamePaused && musicEnabled;
    if (audio != null) {
      unawaited(audio.onAppResumed(allowBgmResume: allowBgmResume));
    }
    if (Get.isRegistered<LeaderboardController>()) {
      unawaited(Get.find<LeaderboardController>().onAppForegrounded());
    }
  }

  void _disposeAppResources() {
    if (_resourcesDisposed) return;
    _resourcesDisposed = true;
    if (Get.isRegistered<AdManager>()) {
      Get.find<AdManager>().cancelPendingPreloads();
      Get.find<AdManager>().onClose();
    }
    final audio = _resolveAudioManager();
    if (audio != null) {
      unawaited(audio.dispose());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _enterBackground();
      case AppLifecycleState.detached:
        _enterBackground();
        _disposeAppResources();
      case AppLifecycleState.resumed:
        _returnForeground();
    }
  }

  @override
  Widget build(BuildContext context) {
    return TickerMode(
      enabled: !_isInBackground,
      child: GetMaterialApp(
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
        playGamesAuthBackend: widget.playGamesAuthBackend,
        playGamesLeaderboardBackend: widget.playGamesLeaderboardBackend,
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
          name: AppRoutes.playerSetup,
          page: () => const PlayerSetupScreen(),
          transition: Transition.fadeIn,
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
        GetPage<void>(
          name: AppRoutes.leaderboard,
          page: () => const LeaderboardScreen(),
          transition: Transition.rightToLeftWithFade,
        ),
      ],
      ),
    );
  }
}
