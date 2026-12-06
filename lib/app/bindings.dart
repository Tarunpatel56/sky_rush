import 'package:get/get.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/coin_manager.dart';
import 'package:sky_rush/game/managers/daily_reward_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/game/managers/mission_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';
import 'package:sky_rush/services/leaderboard_service.dart';
import 'package:sky_rush/services/play_games_auth_service.dart';
import 'package:sky_rush/services/transaction_manager.dart';

/// Dependency injection bindings registered once at app startup.
class AppBindings extends Bindings {
  AppBindings({
    this.storageService,
    this.audioManager,
    this.adBackend,
    this.iapBackend,
    this.purchaseVerifier,
    this.analyticsBackend,
    this.playGamesAuthBackend,
    this.playGamesLeaderboardBackend,
  });

  final StorageService? storageService;
  final AudioManager? audioManager;
  final AdBackend? adBackend;
  final IapBackend? iapBackend;
  final PurchaseVerifier? purchaseVerifier;
  final AnalyticsBackend? analyticsBackend;
  final PlayGamesAuthBackend? playGamesAuthBackend;
  final PlayGamesLeaderboardBackend? playGamesLeaderboardBackend;

  @override
  void dependencies() {
    final storage = _putIfAbsent<StorageService>(
      () => storageService ?? StorageService(),
    );
    final audio = _putIfAbsent<AudioManager>(
      () => audioManager ?? AudioManager(),
    );
    final analytics = _putIfAbsent<AnalyticsManager>(
      () => AnalyticsManager(
        storageService: storage,
        backend: analyticsBackend,
      ),
    );
    final tx = _putIfAbsent<TransactionManager>(
      () => TransactionManager(storageService: storage),
    );
    final coins = _putIfAbsent<CoinManager>(
      () => CoinManager(
        transactionManager: tx,
        audioManager: audio,
        analyticsManager: analytics,
      ),
    );
    final skins = _putIfAbsent<BirdSkinManager>(
      () => BirdSkinManager(
        storageService: storage,
        transactionManager: tx,
        coinManager: coins,
        audioManager: audio,
        analyticsManager: analytics,
      ),
    );
    final ads = _putIfAbsent<AdManager>(
      () => AdManager(
        storageService: storage,
        analyticsManager: analytics,
        audioManager: audio,
        backend: adBackend,
        isGameplayActiveChecker: () =>
            Get.isRegistered<GameController>() &&
            Get.find<GameController>().playState.value == GamePlayState.playing,
        isPreloadDeferredChecker: () =>
            Get.isRegistered<GameController>() &&
            Get.find<GameController>().isGameplayScreenOpen.value &&
            (Get.find<GameController>().playState.value ==
                    GamePlayState.playing ||
                Get.find<GameController>().playState.value ==
                    GamePlayState.ready),
      ),
    );
    _putIfAbsent<AdService>(() => ads);
    final iap = _putIfAbsent<IAPManager>(
      () => IAPManager(
        transactionManager: tx,
        coinManager: coins,
        adManager: ads,
        audioManager: audio,
        verifier: purchaseVerifier,
        backend: iapBackend,
      ),
    );
    _putIfAbsent<PurchaseController>(() => iap);
    _putIfAbsent<DailyRewardManager>(
      () => DailyRewardManager(
        storageService: storage,
        coinManager: coins,
        analyticsManager: analytics,
      ),
    );
    final missions = _putIfAbsent<MissionManager>(
      () => MissionManager(
        storageService: storage,
        coinManager: coins,
      ),
    );
    final settings = _putIfAbsent<SettingsController>(
      () => SettingsController(
        storageService: storage,
        audioManager: audio,
      ),
    );
    final authService = _putIfAbsent<PlayGamesAuthService>(
      () => PlayGamesAuthService(
        storageService: storage,
        backend: playGamesAuthBackend,
      ),
    );
    final leaderboardService = _putIfAbsent<LeaderboardService>(
      () => LeaderboardService(
        storageService: storage,
        authService: authService,
        backend: playGamesLeaderboardBackend,
      ),
    );
    final leaderboard = _putIfAbsent<LeaderboardController>(
      () => LeaderboardController(
        storageService: storage,
        authService: authService,
        service: leaderboardService,
      ),
    );

    _putIfAbsent<GameController>(
      () => GameController(
        settingsController: settings,
        coinManager: coins,
        skinManager: skins,
        missionManager: missions,
        adManager: ads,
        analyticsManager: analytics,
        leaderboardController: leaderboard,
      ),
    );
  }

  T _putIfAbsent<T>(T Function() builder) {
    if (Get.isRegistered<T>()) {
      return Get.find<T>();
    }
    return Get.put<T>(builder(), permanent: true);
  }
}
