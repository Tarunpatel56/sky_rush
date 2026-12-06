import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';
import 'package:sky_rush/services/leaderboard_service.dart';

/// Reactive controller managing GPGS sign-in, profile identity, one-time
/// display-name fallback, score submission & offline queue, and leaderboard state.
class LeaderboardController extends GetxController {
  LeaderboardController({
    required StorageService storageService,
    PlayGamesBackend? backend,
    LeaderboardService? service,
  }) : _service = service ??
            LeaderboardService(
              storageService: storageService,
              backend: backend,
            );

  final LeaderboardService _service;

  final Rx<LeaderboardPlayerProfile> profile = const LeaderboardPlayerProfile(
    playerId: '',
    displayName: '',
  ).obs;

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
  final RxBool needsOneTimeNamePrompt = false.obs;
  final RxInt pendingOfflineScore = 0.obs;
  final RxInt submittedBestScore = 0.obs;

  bool _initialized = false;
  Future<void>? _initInFlight;

  Future<void> initializeOnLaunch() {
    if (_initialized) return Future.value();
    return _initInFlight ??= _runInit();
  }

  Future<void> _runInit() async {
    try {
      await _syncIdentity(interactiveSignIn: false);
      pendingOfflineScore.value = _service.pendingScore;
      submittedBestScore.value = _service.submittedBestScore;
      await _service.flushPendingScore();
      pendingOfflineScore.value = _service.pendingScore;
      submittedBestScore.value = _service.submittedBestScore;
      _initialized = true;
    } catch (e) {
      debugPrint('LeaderboardController init skipped: $e');
      _initInFlight = null;
    }
  }

  Future<bool> signInWithPlayGames() async {
    if (isSigningIn.value) return profile.value.isAuthenticated;
    isSigningIn.value = true;
    try {
      await _syncIdentity(interactiveSignIn: true);
      if (profile.value.isAuthenticated) {
        needsOneTimeNamePrompt.value = false;
        await _service.flushPendingScore();
        pendingOfflineScore.value = _service.pendingScore;
        submittedBestScore.value = _service.submittedBestScore;
        if (isLeaderboardOpen.value) {
          await loadLeaderboard(forceReload: true);
        }
      }
      return profile.value.isAuthenticated;
    } finally {
      isSigningIn.value = false;
    }
  }

  Future<void> saveFallbackDisplayName(String name) async {
    final cleaned = await _service.saveLocalDisplayName(name);
    profile.value = profile.value.copyWith(
      displayName: cleaned,
      isLocalFallbackName: true,
    );
    needsOneTimeNamePrompt.value = false;
  }

  Future<void> _syncIdentity({required bool interactiveSignIn}) async {
    final (nextProfile, switched, needsPrompt) =
        await _service.initializeOrRefreshIdentity(
      interactiveSignIn: interactiveSignIn,
    );

    profile.value = nextProfile;
    if (switched) {
      myPositionEntry.value = null;
      entries.clear();
      pendingOfflineScore.value = _service.pendingScore;
      submittedBestScore.value = _service.submittedBestScore;
    }

    if (needsPrompt && !needsOneTimeNamePrompt.value) {
      needsOneTimeNamePrompt.value = true;
    } else if (nextProfile.isAuthenticated && nextProfile.hasValidName) {
      needsOneTimeNamePrompt.value = false;
    }

    if (switched && isLeaderboardOpen.value && nextProfile.isAuthenticated) {
      await loadLeaderboard(forceReload: true);
    }
  }

  /// Handles foreground returns: detects account switches and retries pending scores.
  Future<void> onAppForegrounded() async {
    await _syncIdentity(interactiveSignIn: false);
    final flushed = await _service.flushPendingScore();
    pendingOfflineScore.value = _service.pendingScore;
    submittedBestScore.value = _service.submittedBestScore;
    if (isLeaderboardOpen.value &&
        (flushed || loadStatus.value == LeaderboardLoadStatus.offline)) {
      await loadLeaderboard(forceReload: flushed);
    }
  }

  /// Submits completed match score cleanly and refreshes leaderboard when online.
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

  Future<void> loadLeaderboard({bool forceReload = false}) async {
    if (isLoading.value) return;
    isLoading.value = true;
    errorMessage.value = '';

    // Show loading spinner immediately when list isn't yet populated.
    if (entries.isEmpty || forceReload) {
      loadStatus.value = LeaderboardLoadStatus.loading;
    }

    try {
      final res = await _service.loadGlobalLeaderboard(
        timeSpan: selectedTimeSpan.value,
        limit: 100,
        forceReload: forceReload,
      );

      pendingOfflineScore.value = _service.pendingScore;
      submittedBestScore.value = _service.submittedBestScore;

      if (res.currentPlayer != null) {
        profile.value = res.currentPlayer!;
        needsOneTimeNamePrompt.value = false;
      }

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
