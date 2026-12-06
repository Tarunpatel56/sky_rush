import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';
import 'package:sky_rush/services/leaderboard_service.dart';
import 'package:sky_rush/services/play_games_auth_service.dart';

/// Reactive coordinator connecting [PlayGamesAuthService] and
/// [LeaderboardService] cleanly to SkyRush UI screens.
class LeaderboardController extends GetxController {
  LeaderboardController({
    required StorageService storageService,
    PlayGamesAuthBackend? authBackend,
    PlayGamesLeaderboardBackend? leaderboardBackend,
    PlayGamesAuthService? authService,
    LeaderboardService? service,
  }) {
    _authService = authService ??
        PlayGamesAuthService(
          storageService: storageService,
          backend: authBackend,
        );
    _service = service ??
        LeaderboardService(
          storageService: storageService,
          authService: _authService,
          backend: leaderboardBackend,
        );
  }

  late final PlayGamesAuthService _authService;
  late final LeaderboardService _service;

  final Rx<LeaderboardPlayerProfile> profile = const LeaderboardPlayerProfile(
    playerId: '',
    displayName: '',
  ).obs;

  final RxBool isSignedIn = false.obs;
  final Rx<LeaderboardTimeSpan> selectedTimeSpan =
      LeaderboardTimeSpan.allTime.obs;
  final Rx<LeaderboardLoadStatus> loadStatus =
      LeaderboardLoadStatus.initial.obs;

  final RxList<LeaderboardEntry> entries = <LeaderboardEntry>[].obs;
  final Rxn<LeaderboardEntry> myPositionEntry = Rxn<LeaderboardEntry>();
  final RxString errorMessage = ''.obs;
  final RxBool isLoading = false.obs;
  final RxBool isSigningIn = false.obs;
  final RxBool isSubmittingScore = false.obs;
  final RxBool isLeaderboardOpen = false.obs;
  final RxInt pendingOfflineScore = 0.obs;
  final RxInt submittedBestScore = 0.obs;

  bool _initialized = false;
  Future<void>? _initInFlight;

  int get _currentLocalBest => Get.isRegistered<SettingsController>()
      ? Get.find<SettingsController>().bestScore.value
      : 0;

  Future<void> initializeOnLaunch() {
    if (_initialized) return Future.value();
    return _initInFlight ??= _runInit();
  }

  Future<void> _runInit() async {
    try {
      await _syncSilentIdentity();
      if (isSignedIn.value) {
        await _service.syncBestEligibleScore(localBestScore: _currentLocalBest);
      }
      pendingOfflineScore.value = _service.pendingScore;
      submittedBestScore.value = _service.submittedBestScore;
      _initialized = true;
    } catch (e) {
      debugPrint('LeaderboardController init skipped: $e');
      _initInFlight = null;
    }
  }

  Future<bool> signInWithPlayGames({int? localBestScore}) async {
    if (isSigningIn.value) return isSignedIn.value;
    isSigningIn.value = true;
    errorMessage.value = '';
    try {
      final (nextProfile, switched, _) = await _authService.signIn();
      profile.value = nextProfile;
      isSignedIn.value = nextProfile.isAuthenticated;

      if (switched) {
        await _service.resetAccountScopedSubmissionCache();
        entries.clear();
        myPositionEntry.value = null;
      }

      if (nextProfile.isAuthenticated) {
        final eligibleBest = localBestScore ?? _currentLocalBest;
        await _service.syncBestEligibleScore(localBestScore: eligibleBest);
        pendingOfflineScore.value = _service.pendingScore;
        submittedBestScore.value = _service.submittedBestScore;
        await loadLeaderboard(forceReload: true);
      } else {
        errorMessage.value = _authService.lastAuthError ??
            'Google Play Games sign-in was unsuccessful.';
        entries.clear();
        myPositionEntry.value = null;
        loadStatus.value = errorMessage.value.toLowerCase().contains('offline')
            ? LeaderboardLoadStatus.offline
            : LeaderboardLoadStatus.error;
        pendingOfflineScore.value = _service.pendingScore;
        submittedBestScore.value = _service.submittedBestScore;
      }
      return nextProfile.isAuthenticated;
    } finally {
      isSigningIn.value = false;
    }
  }

  /// Opens the official Google Play Games leaderboard UI when signed in,
  /// returning [LeaderboardOpenOutcome.unauthenticated] if the player is guest.
  Future<LeaderboardOpenResult> openOfficialLeaderboard({
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
    int? localBestScore,
  }) async {
    errorMessage.value = '';
    final best = localBestScore ?? _currentLocalBest;
    await _syncSilentIdentity();
    if (!isSignedIn.value) {
      return const LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.unauthenticated,
        errorMessage: 'Sign in with Google Play Games to view the leaderboard.',
      );
    }

    final result = await _service.openOfficialLeaderboard(
      timeSpan: timeSpan,
      localBestScore: best,
    );
    pendingOfflineScore.value = _service.pendingScore;
    submittedBestScore.value = _service.submittedBestScore;
    if (!result.isOpened && (result.errorMessage ?? '').isNotEmpty) {
      errorMessage.value = result.errorMessage!;
    }
    return result;
  }

  Future<void> _syncSilentIdentity() async {
    final (nextProfile, switched, _) =
        await _authService.checkSilentAuthStatus();
    profile.value = nextProfile;
    isSignedIn.value = nextProfile.isAuthenticated;
    if (switched) {
      await _service.resetAccountScopedSubmissionCache();
      myPositionEntry.value = null;
      entries.clear();
    }
    pendingOfflineScore.value = _service.pendingScore;
    submittedBestScore.value = _service.submittedBestScore;
  }

  /// Handles foreground lifecycle returns: syncs auth switches & retries pending scores.
  Future<void> onAppForegrounded() async {
    await _syncSilentIdentity();
    if (isSignedIn.value) {
      await _service.flushPendingScore();
    }
    pendingOfflineScore.value = _service.pendingScore;
    submittedBestScore.value = _service.submittedBestScore;
  }

  /// Submits completed Game Over score (never called continuously mid-flight).
  Future<ScoreSubmissionResult> submitScoreAfterGame(int score) async {
    if (score <= 0) {
      return const ScoreSubmissionResult(
        submitted: false,
        errorCode: 'invalid_score',
      );
    }
    isSubmittingScore.value = true;
    try {
      final result = await _service.submitCompletedRunScore(score);
      pendingOfflineScore.value = _service.pendingScore;
      submittedBestScore.value = _service.submittedBestScore;
      if (result.submitted && isLeaderboardOpen.value) {
        await loadLeaderboard(forceReload: true);
      }
      return result;
    } finally {
      isSubmittingScore.value = false;
    }
  }

  Future<void> selectTimeSpan(LeaderboardTimeSpan span) async {
    if (selectedTimeSpan.value == span &&
        loadStatus.value == LeaderboardLoadStatus.loaded) {
      return;
    }
    selectedTimeSpan.value = span;
    await loadLeaderboard(forceReload: false);
  }

  Future<void> retryAndRefresh() => loadLeaderboard(forceReload: true);

  /// Signs out from the Play Games session inside SkyRush cleanly,
  /// preserving local player name and local best score.
  Future<void> signOutFromPlayGames() async {
    await _authService.signOut();
    await _service.resetAccountScopedSubmissionCache();
    isSignedIn.value = false;
    profile.value = _authService.currentProfile ??
        const LeaderboardPlayerProfile(
          playerId: '',
          displayName: '',
          avatarBytes: null,
          isAuthenticated: false,
          isConfigured: true,
          hasPlatformChannel: true,
          isLocalFallbackName: false,
        );
    entries.clear();
    myPositionEntry.value = null;
    pendingOfflineScore.value = 0;
    submittedBestScore.value = 0;
    errorMessage.value = '';
    loadStatus.value = LeaderboardLoadStatus.unauthenticated;
  }

  Future<void> loadLeaderboard({bool forceReload = false}) async {
    if (isLoading.value) return;
    isLoading.value = true;
    errorMessage.value = '';

    loadStatus.value = LeaderboardLoadStatus.loading;

    try {
      await _syncSilentIdentity();
      if (!isSignedIn.value) {
        entries.clear();
        myPositionEntry.value = null;
        loadStatus.value = LeaderboardLoadStatus.unauthenticated;
        return;
      }

      await _service.syncBestEligibleScore(localBestScore: _currentLocalBest);

      final res = await _service.loadGlobalLeaderboard(
        timeSpan: selectedTimeSpan.value,
        limit: 10,
        forceReload: forceReload,
      );

      pendingOfflineScore.value = _service.pendingScore;
      submittedBestScore.value = _service.submittedBestScore;

      if (res.status == LeaderboardLoadStatus.loaded) {
        entries.assignAll(res.entries);
        myPositionEntry.value = res.myEntry;
        loadStatus.value = LeaderboardLoadStatus.loaded;
      } else if (res.status == LeaderboardLoadStatus.empty) {
        entries.clear();
        myPositionEntry.value = res.myEntry;
        loadStatus.value = LeaderboardLoadStatus.empty;
      } else {
        entries.clear();
        myPositionEntry.value = null;
        errorMessage.value = res.errorMessage ?? '';
        loadStatus.value = res.status;
      }
    } catch (e) {
      entries.clear();
      myPositionEntry.value = null;
      errorMessage.value = e.toString();
      loadStatus.value = LeaderboardLoadStatus.error;
    } finally {
      isLoading.value = false;
    }
  }
}
