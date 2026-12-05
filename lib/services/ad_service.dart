import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:sky_rush/core/constants/game_config.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/services/analytics_manager.dart';

/// Screens where Banner Ads are permitted (explicitly excludes active gameplay).
enum AdBannerPlacement {
  homeMenu,
  birdShop,
  coinShop,
}

/// Centralized AdMob IDs separating Google's official Android Test IDs from
/// Sky Rush production IDs.
///
/// Uses Google's official test IDs during development, and automatically switches
/// to production IDs whenever built with `-PADMOB_PROD=true` (via merged manifest
/// verification) or `--dart-define=ADMOB_PRODUCTION=true`.
class AdConfig {
  AdConfig._();

  static const bool compileTimeProductionFlag = bool.fromEnvironment(
    'ADMOB_PRODUCTION',
    defaultValue: false,
  );

  static String? _runtimeManifestAppId;

  static bool get useProductionIds =>
      compileTimeProductionFlag ||
      _runtimeManifestAppId == productionAppId;

  static void setRuntimeManifestAppId(String? appId) {
    final trimmed = appId?.trim();
    _runtimeManifestAppId =
        (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  // Official Google Mobile Ads Android Test IDs (safe for development)
  static const String testAppId = 'ca-app-pub-3940256099942544~3347511713';
  static const String testBannerUnitId = 'ca-app-pub-3940256099942544/6300978111';
  static const String testInterstitialUnitId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String testRewardedUnitId =
      'ca-app-pub-3940256099942544/5224354917';

  // Sky Rush Android Production AdMob IDs
  static const String productionAppId =
      'ca-app-pub-9007636609574082~6324362938';
  static const String productionBannerUnitId =
      'ca-app-pub-9007636609574082/6718068420';
  static const String productionInterstitialUnitId =
      'ca-app-pub-9007636609574082/3217807113';
  static const String productionRewardedUnitId =
      'ca-app-pub-9007636609574082/3506627907';

  static String get appId => useProductionIds ? productionAppId : testAppId;

  static String get bannerAdUnitId =>
      useProductionIds && productionBannerUnitId.isNotEmpty
          ? productionBannerUnitId
          : testBannerUnitId;

  static String get interstitialAdUnitId =>
      useProductionIds && productionInterstitialUnitId.isNotEmpty
          ? productionInterstitialUnitId
          : testInterstitialUnitId;

  static String get rewardedAdUnitId =>
      useProductionIds && productionRewardedUnitId.isNotEmpty
          ? productionRewardedUnitId
          : testRewardedUnitId;
}

class AdShowResult {
  const AdShowResult({
    required this.shown,
    required this.rewardGranted,
    this.rewardEventId,
    this.message,
  });

  final bool shown;
  final bool rewardGranted;
  final String? rewardEventId;
  final String? message;
}

/// Pluggable Mobile Ads backend so unit/widget tests can verify every edge case
/// without requiring live Google Mobile Ads platform channels.
abstract interface class AdBackend {
  Future<void> initializeSdk();

  Future<bool> loadRewardedAd(String adUnitId);
  Future<AdShowResult> showRewardedAd();

  Future<bool> loadInterstitialAd(String adUnitId);
  Future<bool> showInterstitialAd();

  void disposeInterstitial() {}
  void dispose();
}

class GoogleMobileAdsBackend implements AdBackend {
  RewardedAd? _rewardedAd;
  InterstitialAd? _interstitialAd;

  VoidCallback? onLateRewardedLoaded;
  VoidCallback? onLateInterstitialLoaded;

  @override
  Future<void> initializeSdk() async {
    await MobileAds.instance.initialize();
  }

  @override
  Future<bool> loadRewardedAd(String adUnitId) {
    if (_rewardedAd != null) {
      return Future.value(true);
    }
    final completer = Completer<bool>();
    RewardedAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd?.dispose();
          _rewardedAd = ad;
          debugPrint('AdMob RewardedAd loaded ($adUnitId)');
          if (!completer.isCompleted) {
            completer.complete(true);
          } else {
            onLateRewardedLoaded?.call();
          }
        },
        onAdFailedToLoad: (error) {
          debugPrint('AdMob RewardedAd load failed ($adUnitId): $error');
          if (!completer.isCompleted) completer.complete(false);
        },
      ),
    );
    return completer.future.timeout(
      const Duration(seconds: 35),
      onTimeout: () {
        debugPrint('AdMob RewardedAd load timed out ($adUnitId)');
        return false;
      },
    );
  }

  @override
  Future<AdShowResult> showRewardedAd() {
    final ad = _rewardedAd;
    if (ad == null) {
      return Future.value(
        const AdShowResult(
          shown: false,
          rewardGranted: false,
          message: 'Rewarded ad is not ready yet. Please try again in a moment.',
        ),
      );
    }

    final completer = Completer<AdShowResult>();
    var earned = false;
    var callbackTriggered = false;
    _rewardedAd = null;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (closedAd) {
        closedAd.fullScreenContentCallback = null;
        closedAd.dispose();
        if (!completer.isCompleted) {
          completer.complete(
            AdShowResult(
              shown: true,
              rewardGranted: earned,
              rewardEventId: earned
                  ? 'rew_${DateTime.now().microsecondsSinceEpoch}'
                  : null,
              message: earned ? null : 'Ad closed before reward completion.',
            ),
          );
        }
      },
      onAdFailedToShowFullScreenContent: (failedAd, error) {
        failedAd.fullScreenContentCallback = null;
        failedAd.dispose();
        debugPrint('AdMob RewardedAd show failed: $error');
        if (!completer.isCompleted) {
          completer.complete(
            const AdShowResult(
              shown: false,
              rewardGranted: false,
              message: 'Could not display ad. Please check your connection.',
            ),
          );
        }
      },
    );

    ad.show(
      onUserEarnedReward: (_, _) {
        if (callbackTriggered) return;
        callbackTriggered = true;
        earned = true;
      },
    );

    return completer.future;
  }

  @override
  Future<bool> loadInterstitialAd(String adUnitId) {
    if (_interstitialAd != null) {
      return Future.value(true);
    }
    final completer = Completer<bool>();
    InterstitialAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd?.dispose();
          _interstitialAd = ad;
          debugPrint('AdMob InterstitialAd loaded ($adUnitId)');
          if (!completer.isCompleted) {
            completer.complete(true);
          } else {
            onLateInterstitialLoaded?.call();
          }
        },
        onAdFailedToLoad: (error) {
          debugPrint('AdMob InterstitialAd load failed ($adUnitId): $error');
          if (!completer.isCompleted) completer.complete(false);
        },
      ),
    );
    return completer.future.timeout(
      const Duration(seconds: 35),
      onTimeout: () {
        debugPrint('AdMob InterstitialAd load timed out ($adUnitId)');
        return false;
      },
    );
  }

  @override
  Future<bool> showInterstitialAd() {
    final ad = _interstitialAd;
    if (ad == null) return Future.value(false);

    final completer = Completer<bool>();
    _interstitialAd = null;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (closedAd) {
        closedAd.fullScreenContentCallback = null;
        closedAd.dispose();
        if (!completer.isCompleted) completer.complete(true);
      },
      onAdFailedToShowFullScreenContent: (failedAd, error) {
        failedAd.fullScreenContentCallback = null;
        failedAd.dispose();
        debugPrint('AdMob InterstitialAd show failed: $error');
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    ad.show();
    return completer.future;
  }

  @override
  void disposeInterstitial() {
    _interstitialAd?.dispose();
    _interstitialAd = null;
  }

  @override
  void dispose() {
    _rewardedAd?.dispose();
    _rewardedAd = null;
    disposeInterstitial();
  }
}

/// Centralized Sky Rush Google AdMob service managing single SDK initialization,
/// Banner eligibility, frequency-capped Interstitials, verified Rewarded Ads,
/// duplicate-reward prevention, audio pause/resume, and Remove Ads entitlement.
class AdService extends GetxService {
  AdService({
    required StorageService storageService,
    required AnalyticsManager analyticsManager,
    AudioManager? audioManager,
    AdBackend? backend,
    DateTime Function()? clock,
    this.isGameplayActiveChecker,
    this.isPreloadDeferredChecker,
  })  : _storage = storageService,
        _analytics = analyticsManager,
        _audio = audioManager,
        _backend = backend ?? GoogleMobileAdsBackend(),
        _clock = clock ?? DateTime.now {
    if (_backend case final GoogleMobileAdsBackend gma) {
      gma.onLateRewardedLoaded = () {
        if (_disposed || isShowingFullScreenAd.value) return;
        isRewardedReady.value = true;
        _rewardedFailures = 0;
        _nextRewardedRetryAt = DateTime.fromMillisecondsSinceEpoch(0);
      };
      gma.onLateInterstitialLoaded = () {
        if (_disposed || adsRemoved.value || isShowingFullScreenAd.value) {
          return;
        }
        isInterstitialReady.value = true;
        _interstitialFailures = 0;
        _nextInterstitialRetryAt = DateTime.fromMillisecondsSinceEpoch(0);
      };
    }
  }

  final StorageService _storage;
  final AnalyticsManager _analytics;
  final AudioManager? _audio;
  final AdBackend _backend;
  final DateTime Function() _clock;
  final bool Function()? isGameplayActiveChecker;
  final bool Function()? isPreloadDeferredChecker;

  final Set<String> _dispatchedRewardIds = {};

  final RxBool adsRemoved = false.obs;
  final RxBool isSdkReady = false.obs;
  final RxBool isRewardedReady = false.obs;
  final RxBool isInterstitialReady = false.obs;
  final RxBool isShowingFullScreenAd = false.obs;

  Future<void>? _initInFlight;
  Future<bool>? _rewardedLoadInFlight;
  Future<bool>? _interstitialLoadInFlight;
  DateTime _nextRewardedRetryAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _nextInterstitialRetryAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _rewardedFailures = 0;
  int _interstitialFailures = 0;

  int _runsSinceLastInterstitial = 0;
  DateTime _lastInterstitialAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastMenuRewardAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _rewardedPreloadTimer;
  Timer? _interstitialPreloadTimer;
  bool _pausedMusicForAd = false;
  bool _disposed = false;

  bool get isSdkInitialized => isSdkReady.value;
  int get runsSinceLastInterstitial => _runsSinceLastInterstitial;

  /// Initializes MobileAds strictly once across app lifetime.
  Future<void> initialize() {
    if (isSdkReady.value) return Future.value();
    return _initInFlight ??= _runInitializeOnce();
  }

  static const MethodChannel _appConfigChannel =
      MethodChannel('com.skyrush.sky_rush/app_config');

  Future<void> _syncManifestAdmobConfig() async {
    if (_backend is! GoogleMobileAdsBackend) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final manifestAppId =
          await _appConfigChannel.invokeMethod<String>('getAdmobAppId');
      if (manifestAppId != null && manifestAppId.isNotEmpty) {
        AdConfig.setRuntimeManifestAppId(manifestAppId);
      }
    } catch (_) {
      // Safe fallback when native app_config channel is unavailable.
    }
  }

  Future<void> _runInitializeOnce() async {
    try {
      await _syncManifestAdmobConfig();
      await _storage.init();
      adsRemoved.value = _storage.getRemoveAdsOwned();

      await _backend.initializeSdk();
      isSdkReady.value = true;

      if (_backend is GoogleMobileAdsBackend) {
        // Stagger initial Chromium WebView ad warmups cleanly so startup Runs 1-2 stay smooth.
        _rewardedPreloadTimer?.cancel();
        _rewardedPreloadTimer = Timer(const Duration(milliseconds: 1200), () {
          _rewardedPreloadTimer = null;
          if (_disposed || _shouldDeferPreload()) return;
          unawaited(preloadRewardedAd());
        });
        if (!adsRemoved.value) {
          _interstitialPreloadTimer?.cancel();
          _interstitialPreloadTimer =
              Timer(const Duration(milliseconds: 3000), () {
            _interstitialPreloadTimer = null;
            if (_disposed || adsRemoved.value || _shouldDeferPreload()) return;
            unawaited(preloadInterstitialAd());
          });
        }
      } else {
        unawaited(preloadRewardedAd());
        if (!adsRemoved.value) {
          unawaited(preloadInterstitialAd());
        }
      }
    } catch (e) {
      debugPrint('MobileAds SDK init failed (offline/unavailable): $e');
      _initInFlight = null;
    }
  }

  /// Updates Remove Ads entitlement immediately and drops cached interstitials.
  Future<void> setRemoveAdsOwned(bool owned) async {
    adsRemoved.value = owned;
    await _storage.setRemoveAdsOwned(owned);
    if (owned) {
      isInterstitialReady.value = false;
      _backend.disposeInterstitial();
    } else if (isSdkReady.value) {
      unawaited(preloadInterstitialAd());
    }
  }

  bool _isActiveGameplayBlocked(bool explicitFlag) =>
      explicitFlag || (isGameplayActiveChecker?.call() ?? false);

  /// Whether Banner Ads are permitted on non-gameplay screens.
  bool canShowBannerFor(AdBannerPlacement placement) =>
      !adsRemoved.value &&
      isSdkReady.value &&
      !(isGameplayActiveChecker?.call() ?? false);

  bool _shouldDeferPreload() =>
      (isGameplayActiveChecker?.call() ?? false) ||
      (isPreloadDeferredChecker?.call() ?? false);

  /// Cancels queued post-ad preloads immediately when entering active/ready gameplay.
  void cancelPendingPreloads() {
    _rewardedPreloadTimer?.cancel();
    _rewardedPreloadTimer = null;
    _interstitialPreloadTimer?.cancel();
    _interstitialPreloadTimer = null;
  }

  Future<bool> preloadRewardedAd({bool respectBackoff = false}) {
    if (_disposed ||
        !isSdkReady.value ||
        isShowingFullScreenAd.value ||
        _shouldDeferPreload()) {
      return Future.value(false);
    }
    if (respectBackoff && _clock().isBefore(_nextRewardedRetryAt)) {
      return Future.value(false);
    }
    return _rewardedLoadInFlight ??= _loadRewardedInternal();
  }

  Future<bool> _loadRewardedInternal() async {
    try {
      final loaded = await _backend.loadRewardedAd(AdConfig.rewardedAdUnitId);
      isRewardedReady.value = loaded;
      if (loaded) {
        _rewardedFailures = 0;
        _nextRewardedRetryAt = DateTime.fromMillisecondsSinceEpoch(0);
      } else {
        _rewardedFailures = (_rewardedFailures + 1).clamp(1, 3);
        final delaySec =
            _rewardedFailures == 1 ? 4 : (_rewardedFailures == 2 ? 10 : 25);
        _nextRewardedRetryAt = _clock().add(Duration(seconds: delaySec));
      }
      return loaded;
    } catch (_) {
      isRewardedReady.value = false;
      return false;
    } finally {
      _rewardedLoadInFlight = null;
    }
  }

  Future<bool> preloadInterstitialAd({bool respectBackoff = false}) {
    if (_disposed ||
        !isSdkReady.value ||
        adsRemoved.value ||
        isShowingFullScreenAd.value ||
        _shouldDeferPreload()) {
      return Future.value(false);
    }
    if (respectBackoff && _clock().isBefore(_nextInterstitialRetryAt)) {
      return Future.value(false);
    }
    return _interstitialLoadInFlight ??= _loadInterstitialInternal();
  }

  /// Defers heavy WebView/Chromium ad preloading slightly past ad dismissal so
  /// route transitions, audio resume, and post-ad frames render smoothly.
  void _schedulePostAdPreload({required bool rewarded}) {
    if (_disposed || !isSdkReady.value) return;
    if (_shouldDeferPreload()) return;
    if (!rewarded && adsRemoved.value) return;

    if (_backend is! GoogleMobileAdsBackend) {
      unawaited(rewarded ? preloadRewardedAd() : preloadInterstitialAd());
      return;
    }

    if (rewarded) {
      _rewardedPreloadTimer?.cancel();
      _rewardedPreloadTimer = Timer(const Duration(milliseconds: 850), () {
        _rewardedPreloadTimer = null;
        if (_disposed || _shouldDeferPreload()) return;
        unawaited(preloadRewardedAd());
      });
    } else {
      _interstitialPreloadTimer?.cancel();
      _interstitialPreloadTimer = Timer(const Duration(milliseconds: 900), () {
        _interstitialPreloadTimer = null;
        if (_disposed || adsRemoved.value || _shouldDeferPreload()) {
          return;
        }
        unawaited(preloadInterstitialAd());
      });
    }
  }

  Future<bool> _loadInterstitialInternal() async {
    try {
      final loaded =
          await _backend.loadInterstitialAd(AdConfig.interstitialAdUnitId);
      isInterstitialReady.value = loaded;
      if (loaded) {
        _interstitialFailures = 0;
        _nextInterstitialRetryAt = DateTime.fromMillisecondsSinceEpoch(0);
      } else {
        _interstitialFailures = (_interstitialFailures + 1).clamp(1, 3);
        final delaySec = _interstitialFailures == 1
            ? 5
            : (_interstitialFailures == 2 ? 15 : 30);
        _nextInterstitialRetryAt = _clock().add(Duration(seconds: delaySec));
      }
      return loaded;
    } catch (_) {
      isInterstitialReady.value = false;
      return false;
    } finally {
      _interstitialLoadInFlight = null;
    }
  }

  int remainingMenuRewardCooldownSeconds() {
    final elapsed = _clock().difference(_lastMenuRewardAt).inSeconds;
    final rem = GameConfig.rewardedMenuCooldownSeconds - elapsed;
    return rem > 0 ? rem : 0;
  }

  /// Displays a voluntary Rewarded Ad and grants [onRewardEarned] strictly once
  /// upon verified completion (never during active gameplay, cancellation, or error).
  Future<AdShowResult> showRewardedAd({
    required String placement,
    required Future<void> Function(String rewardEventId) onRewardEarned,
    bool enforceMenuCooldown = false,
    bool isGameplayActive = false,
  }) async {
    if (_isActiveGameplayBlocked(isGameplayActive)) {
      return const AdShowResult(
        shown: false,
        rewardGranted: false,
        message: 'Ads are disabled during active gameplay.',
      );
    }

    if (isShowingFullScreenAd.value) {
      return const AdShowResult(
        shown: false,
        rewardGranted: false,
        message: 'An ad is already open.',
      );
    }

    if (enforceMenuCooldown) {
      final remaining = remainingMenuRewardCooldownSeconds();
      if (remaining > 0) {
        return AdShowResult(
          shown: false,
          rewardGranted: false,
          message: 'Next bonus ad ready in ${remaining}s.',
        );
      }
    }

    if (!isRewardedReady.value) {
      final loaded = await preloadRewardedAd();
      if (!loaded) {
        return const AdShowResult(
          shown: false,
          rewardGranted: false,
          message:
              'Ad unavailable right now. Please check your internet connection.',
        );
      }
      if (isShowingFullScreenAd.value) {
        return const AdShowResult(
          shown: false,
          rewardGranted: false,
          message: 'An ad is already open.',
        );
      }
    }

    isShowingFullScreenAd.value = true;
    isRewardedReady.value = false;
    _pausedMusicForAd = _audio?.isBgmActive ?? false;
    if (_pausedMusicForAd) {
      await _audio?.pauseMusic(fromLifecycle: true);
    }

    var callbackDispatched = false;
    try {
      final result = await _backend.showRewardedAd();
      if (_isActiveGameplayBlocked(isGameplayActive)) {
        return AdShowResult(
          shown: result.shown,
          rewardGranted: false,
          message: 'Ads are disabled during active gameplay.',
        );
      }
      if (result.rewardGranted &&
          result.rewardEventId != null &&
          !callbackDispatched &&
          !_dispatchedRewardIds.contains(result.rewardEventId)) {
        callbackDispatched = true;
        _dispatchedRewardIds.add(result.rewardEventId!);
        if (_dispatchedRewardIds.length > 200) {
          _dispatchedRewardIds.remove(_dispatchedRewardIds.first);
        }
        if (enforceMenuCooldown) {
          _lastMenuRewardAt = _clock();
        }
        await onRewardEarned(result.rewardEventId!);
        unawaited(_analytics.logRewardedAdCompleted(placement: placement));
      } else if (result.rewardGranted &&
          result.rewardEventId != null &&
          _dispatchedRewardIds.contains(result.rewardEventId)) {
        return const AdShowResult(
          shown: true,
          rewardGranted: false,
          message: 'Reward already claimed.',
        );
      }
      return result;
    } catch (_) {
      return const AdShowResult(
        shown: false,
        rewardGranted: false,
        message: 'Failed to display rewarded ad.',
      );
    } finally {
      isShowingFullScreenAd.value = false;
      if (_pausedMusicForAd) {
        _pausedMusicForAd = false;
        unawaited(_audio?.resumeMusic());
      }
      _schedulePostAdPreload(rewarded: true);
    }
  }

  /// Evaluates gameplay state, Remove Ads ownership, and frequency limits
  /// strictly after Game Over before showing an Interstitial Ad.
  Future<bool> maybeShowInterstitialAfterGameOver({
    required int totalGamesPlayed,
    bool isGameplayActive = false,
  }) async {
    if (_isActiveGameplayBlocked(isGameplayActive) ||
        adsRemoved.value ||
        isShowingFullScreenAd.value) {
      return false;
    }

    _runsSinceLastInterstitial++;

    if (_runsSinceLastInterstitial <
        GameConfig.maxInterstitialFreeRunsBetweenAds) {
      return false;
    }

    final elapsedSec = _clock().difference(_lastInterstitialAt).inSeconds;
    if (elapsedSec < GameConfig.interstitialMinCooldownSeconds) {
      return false;
    }

    if (!isInterstitialReady.value) {
      unawaited(preloadInterstitialAd(respectBackoff: true));
      return false;
    }

    isShowingFullScreenAd.value = true;
    isInterstitialReady.value = false;
    _pausedMusicForAd = _audio?.isBgmActive ?? false;
    if (_pausedMusicForAd) {
      await _audio?.pauseMusic(fromLifecycle: true);
    }

    try {
      final shown = await _backend.showInterstitialAd();
      if (shown) {
        _runsSinceLastInterstitial = 0;
        _lastInterstitialAt = _clock();
        unawaited(_analytics.logInterstitialImpression(runNumber: totalGamesPlayed));
      }
      return shown;
    } catch (_) {
      return false;
    } finally {
      isShowingFullScreenAd.value = false;
      if (_pausedMusicForAd) {
        _pausedMusicForAd = false;
        unawaited(_audio?.resumeMusic());
      }
      _schedulePostAdPreload(rewarded: false);
    }
  }

  @override
  void onClose() {
    _disposed = true;
    _rewardedPreloadTimer?.cancel();
    _interstitialPreloadTimer?.cancel();
    _rewardedPreloadTimer = null;
    _interstitialPreloadTimer = null;
    _backend.dispose();
    super.onClose();
  }
}
