import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:games_services/games_services.dart' as gs;
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';
import 'package:sky_rush/services/play_games_auth_service.dart';

/// Pluggable backend wrapping `games_services` v2 leaderboard calls and mocks.
abstract class PlayGamesLeaderboardBackend {
  Future<ScoreSubmissionResult> submitScore({
    required String leaderboardId,
    required int score,
  });

  Future<LeaderboardOpenResult> showLeaderboard({
    required String leaderboardId,
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
  });

  Future<LeaderboardFetchResult> loadLeaderboard({
    required String leaderboardId,
    required LeaderboardTimeSpan timeSpan,
    int limit = 100,
    bool forceReload = false,
  });
}

/// Official `games_services` Play Games Services v2 leaderboard adapter.
class GamesServicesLeaderboardBackend implements PlayGamesLeaderboardBackend {
  const GamesServicesLeaderboardBackend();

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<ScoreSubmissionResult> submitScore({
    required String leaderboardId,
    required int score,
  }) async {
    if (!_isAndroid) {
      return const ScoreSubmissionResult(
        submitted: false,
        configured: false,
        hasPlatformChannel: false,
      );
    }

    try {
      await gs.Leaderboards.submitScore(
        score: gs.Score(
          androidLeaderboardID: leaderboardId,
          value: score,
        ),
      );
      return ScoreSubmissionResult(
        submitted: true,
        configured: true,
        rawScore: score,
        formattedScore: formatScore(score),
      );
    } on MissingPluginException {
      return const ScoreSubmissionResult(
        submitted: false,
        configured: false,
        hasPlatformChannel: false,
      );
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      final unauth = code.contains('not_authenticated') ||
          code.contains('failed_to_authenticate');
      final offline = msg.contains('network') ||
          msg.contains('offline') ||
          msg.contains('internet') ||
          msg.contains('timeout');
      return ScoreSubmissionResult(
        submitted: false,
        configured: true,
        offline: offline,
        unauthenticated: unauth,
        errorCode: e.code,
        errorMessage: e.message,
      );
    } catch (e) {
      return ScoreSubmissionResult(
        submitted: false,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<LeaderboardOpenResult> showLeaderboard({
    required String leaderboardId,
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
  }) async {
    if (!_isAndroid) {
      return const LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.notConfigured,
        errorMessage: 'Google Play Games is only supported on Android.',
      );
    }

    try {
      await gs.Leaderboards.showLeaderboards(
        androidLeaderboardID: leaderboardId,
        timeScope: _mapTimeScope(timeSpan),
        playerScope: gs.PlayerScope.global,
      );
      return const LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.opened,
      );
    } on MissingPluginException {
      return const LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.notConfigured,
        errorMessage: 'Google Play Games Services is not available.',
      );
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code.contains('not_authenticated') ||
          code.contains('failed_to_authenticate')) {
        return const LeaderboardOpenResult(
          outcome: LeaderboardOpenOutcome.unauthenticated,
          errorMessage: 'Please sign in with Google Play Games first.',
        );
      }
      if (msg.contains('network') ||
          msg.contains('offline') ||
          msg.contains('internet') ||
          msg.contains('timeout')) {
        return const LeaderboardOpenResult(
          outcome: LeaderboardOpenOutcome.offline,
          errorMessage:
              'Connect to the internet to open the Global Leaderboard.',
        );
      }
      return LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.error,
        errorMessage: (e.message ?? '').trim().isNotEmpty
            ? e.message!.trim()
            : 'Unable to open Google Play Games leaderboard.',
      );
    } catch (e) {
      return LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.error,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<LeaderboardFetchResult> loadLeaderboard({
    required String leaderboardId,
    required LeaderboardTimeSpan timeSpan,
    int limit = 10,
    bool forceReload = false,
  }) async {
    if (!_isAndroid) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.notConfigured,
        hasPlatformChannel: false,
      );
    }

    try {
      final scope = _mapTimeScope(timeSpan);
      final scores = await gs.Leaderboards.loadLeaderboardScores(
            androidLeaderboardID: leaderboardId,
            scope: gs.PlayerScope.global,
            timeScope: scope,
            maxResults: limit.clamp(1, 25),
            forceRefresh: forceReload,
            ignoreImages: true,
          ) ??
          const <gs.LeaderboardScoreData>[];

      gs.LeaderboardScoreData? myObj;
      try {
        myObj = await gs.Leaderboards.getPlayerScoreObject(
          androidLeaderboardID: leaderboardId,
          scope: gs.PlayerScope.global,
          timeScope: scope,
        );
      } catch (_) {}

      final entries = scores
          .map(
            (item) => LeaderboardEntry(
              playerId: (item.scoreHolder.playerID ?? '').trim(),
              displayName: item.scoreHolder.displayName.trim().isNotEmpty
                  ? item.scoreHolder.displayName.trim()
                  : 'Player',
              rank: item.rank > 0 ? item.rank : null,
              displayRank: item.rank > 0 ? '#${item.rank}' : '--',
              score: item.rawScore,
              formattedScore: item.displayScore.trim().isNotEmpty
                  ? item.displayScore.trim()
                  : formatScore(item.rawScore),
            ),
          )
          .toList(growable: false);

      final myEntry = myObj == null
          ? null
          : LeaderboardEntry(
              playerId: (myObj.scoreHolder.playerID ?? '').trim(),
              displayName: myObj.scoreHolder.displayName,
              rank: myObj.rank > 0 ? myObj.rank : null,
              displayRank: myObj.rank > 0 ? '#${myObj.rank}' : '--',
              score: myObj.rawScore,
              formattedScore: myObj.displayScore.trim().isNotEmpty
                  ? myObj.displayScore.trim()
                  : formatScore(myObj.rawScore),
              isCurrentPlayer: true,
            );

      return LeaderboardFetchResult(
        status: entries.isEmpty
            ? LeaderboardLoadStatus.empty
            : LeaderboardLoadStatus.loaded,
        configured: true,
        isAuthenticated: true,
        hasPlatformChannel: true,
        hasNetwork: true,
        entries: entries,
        myEntry: myEntry,
      );
    } on MissingPluginException {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.notConfigured,
        hasPlatformChannel: false,
      );
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code.contains('not_authenticated') ||
          code.contains('failed_to_authenticate')) {
        return const LeaderboardFetchResult(
          status: LeaderboardLoadStatus.unauthenticated,
          configured: true,
          isAuthenticated: false,
        );
      }
      if (msg.contains('network') ||
          msg.contains('offline') ||
          msg.contains('internet') ||
          msg.contains('timeout')) {
        return const LeaderboardFetchResult(
          status: LeaderboardLoadStatus.offline,
          configured: true,
          hasNetwork: false,
        );
      }
      return LeaderboardFetchResult(
        status: LeaderboardLoadStatus.error,
        configured: true,
        errorMessage: (e.message ?? '').trim().isNotEmpty
            ? e.message!.trim()
            : 'Unable to load Google Play Games leaderboard (${e.code}).',
      );
    } catch (e) {
      return LeaderboardFetchResult(
        status: LeaderboardLoadStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  static gs.TimeScope _mapTimeScope(LeaderboardTimeSpan span) {
    return switch (span) {
      LeaderboardTimeSpan.daily => gs.TimeScope.today,
      LeaderboardTimeSpan.weekly => gs.TimeScope.week,
      LeaderboardTimeSpan.allTime => gs.TimeScope.allTime,
    };
  }

  static String formatScore(int score) {
    final s = score.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

/// Coordinates Play Games score submissions, duplicate/lower-score guards,
/// offline queuing, and launching the official Google Play Games leaderboard UI.
class LeaderboardService {
  LeaderboardService({
    required StorageService storageService,
    PlayGamesAuthService? authService,
    PlayGamesLeaderboardBackend? backend,
    DateTime Function()? clock,
    this.leaderboardId = AppConstants.playGamesGlobalLeaderboardId,
  })  : _storage = storageService,
        _authService =
            authService ?? PlayGamesAuthService(storageService: storageService),
        _backend = backend ?? const GamesServicesLeaderboardBackend(),
        _clock = clock ?? DateTime.now;

  final StorageService _storage;
  final PlayGamesAuthService _authService;
  final PlayGamesLeaderboardBackend _backend;
  final DateTime Function() _clock;
  final String leaderboardId;

  Future<bool>? _flushInFlight;

  int get pendingScore => _storage.getPendingLeaderboardScore();
  int get submittedBestScore => _storage.getSubmittedBestLeaderboardScore();

  String _todayUtcKey() {
    final now = _clock().toUtc();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  /// Clears per-account cached submission markers when GPGS account switches.
  Future<void> resetAccountScopedSubmissionCache() async {
    await _storage.init();
    await _storage.setSubmittedBestLeaderboardScore(0);
    await _storage.setSubmittedDailyBest(dateKey: '', score: 0);
    await _storage.setPendingLeaderboardScore(0);
  }

  /// Submits a valid completed Game Over score only if it beats the prior
  /// confirmed high score (preserving local/offline scores cleanly).
  Future<ScoreSubmissionResult> submitCompletedRunScore(int finalScore) async {
    await _storage.init();
    if (finalScore <= 0) {
      return const ScoreSubmissionResult(
        submitted: false,
        errorCode: 'invalid_score',
      );
    }

    final bestAllTime = _storage.getSubmittedBestLeaderboardScore();
    final pending = _storage.getPendingLeaderboardScore();
    final candidate = math.max(finalScore, pending);

    if (candidate <= bestAllTime) {
      if (pending > 0 && pending <= bestAllTime) {
        await _storage.setPendingLeaderboardScore(0);
      }
      return ScoreSubmissionResult(
        submitted: false,
        rawScore: finalScore,
        formattedScore: GamesServicesLeaderboardBackend.formatScore(finalScore),
        errorCode: 'already_submitted_higher_or_equal',
      );
    }

    // Queue highest score locally so offline / guest runs never lose progress.
    await _storage.setPendingLeaderboardScore(candidate);

    final res = await _backend.submitScore(
      leaderboardId: leaderboardId,
      score: candidate,
    );
    if (res.submitted) {
      await _recordConfirmedSubmission(candidate);
    }
    return res;
  }

  /// Submits any higher local best or pending score after sign-in/reconnection.
  Future<bool> syncBestEligibleScore({int localBestScore = 0}) async {
    await _storage.init();
    final pending = _storage.getPendingLeaderboardScore();
    final submitted = _storage.getSubmittedBestLeaderboardScore();
    final candidate = math.max(localBestScore, pending);
    if (candidate <= submitted || candidate <= 0) {
      if (pending > 0 && pending <= submitted) {
        await _storage.setPendingLeaderboardScore(0);
      }
      return false;
    }

    await _storage.setPendingLeaderboardScore(candidate);
    return flushPendingScore();
  }

  /// Retries any queued high score once authenticated and online.
  Future<bool> flushPendingScore() {
    return _flushInFlight ??= _doFlushPending().whenComplete(() {
      _flushInFlight = null;
    });
  }

  Future<bool> _doFlushPending() async {
    await _storage.init();
    final pending = _storage.getPendingLeaderboardScore();
    final submitted = _storage.getSubmittedBestLeaderboardScore();
    if (pending <= 0 || pending <= submitted) {
      if (pending > 0 && pending <= submitted) {
        await _storage.setPendingLeaderboardScore(0);
      }
      return false;
    }

    final res = await _backend.submitScore(
      leaderboardId: leaderboardId,
      score: pending,
    );
    if (res.submitted) {
      await _recordConfirmedSubmission(pending);
      return true;
    }
    return false;
  }

  Future<void> _recordConfirmedSubmission(int score) async {
    await _storage.setPendingLeaderboardScore(0);
    final prevAll = _storage.getSubmittedBestLeaderboardScore();
    if (score > prevAll) {
      await _storage.setSubmittedBestLeaderboardScore(score);
    }
    final today = _todayUtcKey();
    final prevDay = _storage.getSubmittedDailyDate() == today
        ? _storage.getSubmittedDailyScore()
        : 0;
    if (score > prevDay) {
      await _storage.setSubmittedDailyBest(dateKey: today, score: score);
    }
  }

  /// Opens the official Google Play Games leaderboard (`Cgklw_zUkuQNEAIQAQ`).
  Future<LeaderboardOpenResult> openOfficialLeaderboard({
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
    int localBestScore = 0,
  }) async {
    await _storage.init();
    final (profile, switched, _) = await _authService.checkSilentAuthStatus();
    if (switched) {
      await resetAccountScopedSubmissionCache();
    }
    if (!profile.isAuthenticated) {
      return const LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.unauthenticated,
        errorMessage: 'Sign in with Google Play Games to view the leaderboard.',
      );
    }

    await syncBestEligibleScore(localBestScore: localBestScore);
    return _backend.showLeaderboard(
      leaderboardId: leaderboardId,
      timeSpan: timeSpan,
    );
  }

  /// Loads Play Games entries when requested programmatically with strict sorting.
  Future<LeaderboardFetchResult> loadGlobalLeaderboard({
    required LeaderboardTimeSpan timeSpan,
    int limit = 10,
    bool forceReload = false,
  }) async {
    await _storage.init();
    await flushPendingScore();

    final raw = await _backend.loadLeaderboard(
      leaderboardId: leaderboardId,
      timeSpan: timeSpan,
      limit: limit,
      forceReload: forceReload,
    );

    if (raw.status != LeaderboardLoadStatus.loaded) {
      return raw;
    }

    final currentId = raw.currentPlayer?.playerId ??
        _authService.currentProfile?.playerId ??
        _storage.getGpgsPlayerId();
    final normalizedTop = normalizeAndRankEntries(
      raw.entries,
      currentPlayerId: currentId,
      maxEntries: limit,
    );

    LeaderboardEntry? myResolved;
    for (final entry in normalizedTop) {
      if (entry.isCurrentPlayer) {
        myResolved = entry;
        break;
      }
    }
    myResolved ??= raw.myEntry?.copyWith(isCurrentPlayer: true);

    if (normalizedTop.isEmpty) {
      return LeaderboardFetchResult(
        status: LeaderboardLoadStatus.empty,
        configured: raw.configured,
        isAuthenticated: raw.isAuthenticated,
        hasPlatformChannel: raw.hasPlatformChannel,
        hasNetwork: raw.hasNetwork,
        currentPlayer: raw.currentPlayer,
        entries: const [],
        myEntry: myResolved,
      );
    }

    return LeaderboardFetchResult(
      status: LeaderboardLoadStatus.loaded,
      configured: raw.configured,
      isAuthenticated: raw.isAuthenticated,
      hasPlatformChannel: raw.hasPlatformChannel,
      hasNetwork: raw.hasNetwork,
      currentPlayer: raw.currentPlayer,
      entries: normalizedTop,
      myEntry: myResolved,
    );
  }

  /// Enforces strictly descending score ordering, deduplication, and fair ranks.
  static List<LeaderboardEntry> normalizeAndRankEntries(
    List<LeaderboardEntry> rawEntries, {
    required String currentPlayerId,
    int maxEntries = 100,
  }) {
    final dedupedByKey = <String, LeaderboardEntry>{};

    for (final entry in rawEntries) {
      final key = entry.playerId.trim().isNotEmpty
          ? entry.playerId.trim()
          : '${entry.displayName.trim().toLowerCase()}#${entry.score}';
      final normalized = entry.copyWith(
        isCurrentPlayer: entry.isCurrentPlayer ||
            (currentPlayerId.isNotEmpty && entry.playerId == currentPlayerId),
      );

      final existing = dedupedByKey[key];
      if (existing == null ||
          normalized.score > existing.score ||
          (normalized.score == existing.score &&
              (normalized.rank ?? 1 << 30) < (existing.rank ?? 1 << 30))) {
        dedupedByKey[key] = normalized;
      }
    }

    final sorted = dedupedByKey.values.toList(growable: false)
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;
        final ra = a.rank ?? 1 << 30;
        final rb = b.rank ?? 1 << 30;
        final rankCmp = ra.compareTo(rb);
        if (rankCmp != 0) return rankCmp;
        return a.playerId.compareTo(b.playerId);
      });

    final serverRanksMonotonic = _areRanksConsistentWithScores(sorted);

    final out = <LeaderboardEntry>[];
    var currentDenseRank = 1;
    for (var i = 0; i < sorted.length && out.length < maxEntries; i++) {
      final item = sorted[i];
      if (!serverRanksMonotonic && i > 0 && item.score < sorted[i - 1].score) {
        currentDenseRank = i + 1;
      }
      final resolvedRank =
          serverRanksMonotonic ? item.rank! : currentDenseRank;
      final resolvedDisplayRank =
          (serverRanksMonotonic && item.displayRank.trim().isNotEmpty)
              ? item.displayRank
              : GamesServicesLeaderboardBackend.formatScore(resolvedRank);
      out.add(
        item.copyWith(
          rank: resolvedRank,
          displayRank: resolvedDisplayRank,
        ),
      );
    }

    return out;
  }

  static bool _areRanksConsistentWithScores(List<LeaderboardEntry> sorted) {
    if (sorted.isEmpty) return true;
    var lastRank = 0;
    for (var i = 0; i < sorted.length; i++) {
      final rank = sorted[i].rank;
      if (rank == null || rank <= 0) return false;
      if (i == 0) {
        if (rank != 1) return false;
        lastRank = rank;
        continue;
      }
      final prevScore = sorted[i - 1].score;
      final curScore = sorted[i].score;
      if (curScore < prevScore && rank <= lastRank) {
        return false;
      }
      if (curScore == prevScore && rank < lastRank) {
        return false;
      }
      lastRank = rank;
    }
    return true;
  }
}
