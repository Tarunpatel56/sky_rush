import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';

/// Pluggable backend wrapping Android Play Games Services v2 and test doubles.
abstract class PlayGamesBackend {
  Future<PlayGamesAuthResult> checkAuthStatus();
  Future<PlayGamesAuthResult> signIn();
  Future<ScoreSubmissionResult> submitScore({
    required int score,
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
  });
  Future<LeaderboardFetchResult> loadLeaderboard({
    required LeaderboardTimeSpan timeSpan,
    int limit = 100,
    bool forceReload = false,
  });
}

/// Real Android MethodChannel backend talking to `PlayGamesBridge.kt`.
class MethodChannelPlayGamesBackend implements PlayGamesBackend {
  static const MethodChannel _channel =
      MethodChannel('com.skyrush.sky_rush/play_games');

  @override
  Future<PlayGamesAuthResult> checkAuthStatus() => _invokeAuth('checkAuthStatus');

  @override
  Future<PlayGamesAuthResult> signIn() => _invokeAuth('signIn');

  Future<PlayGamesAuthResult> _invokeAuth(String method) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const PlayGamesAuthResult(
        configured: false,
        isAuthenticated: false,
        hasPlatformChannel: false,
        errorCode: 'unsupported_platform',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(method);
      if (raw == null) {
        return const PlayGamesAuthResult(
          configured: false,
          isAuthenticated: false,
          hasPlatformChannel: false,
        );
      }
      return PlayGamesAuthResult(
        configured: raw['configured'] == true,
        isAuthenticated: raw['isAuthenticated'] == true,
        hasPlatformChannel: true,
        hasNetwork: raw['hasNetwork'] != false,
        cancelled: raw['cancelled'] == true,
        playerId: (raw['playerId'] ?? '').toString(),
        displayName: (raw['displayName'] ?? '').toString(),
        avatarBytes: _decodeAvatar(raw['avatarBase64']),
        errorCode: raw['errorCode']?.toString(),
        errorMessage: raw['errorMessage']?.toString(),
      );
    } on MissingPluginException {
      return const PlayGamesAuthResult(
        configured: false,
        isAuthenticated: false,
        hasPlatformChannel: false,
      );
    } catch (e) {
      return PlayGamesAuthResult(
        configured: true,
        isAuthenticated: false,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<ScoreSubmissionResult> submitScore({
    required int score,
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const ScoreSubmissionResult(
        submitted: false,
        configured: false,
        hasPlatformChannel: false,
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'submitScore',
        <String, Object>{
          'score': score,
          'timeSpan': timeSpan.wireValue,
        },
      );
      if (raw == null) {
        return const ScoreSubmissionResult(
          submitted: false,
          hasPlatformChannel: false,
        );
      }
      return ScoreSubmissionResult(
        submitted: raw['submitted'] == true,
        configured: raw['configured'] != false,
        offline: raw['offline'] == true,
        unauthenticated: raw['unauthenticated'] == true,
        rawScore: (raw['rawScore'] as num?)?.toInt() ?? score,
        formattedScore: (raw['formattedScore'] ?? score.toString()).toString(),
        isNewBest: raw['isNewBest'] == true,
        errorCode: raw['errorCode']?.toString(),
        errorMessage: raw['errorMessage']?.toString(),
      );
    } on MissingPluginException {
      return const ScoreSubmissionResult(
        submitted: false,
        configured: false,
        hasPlatformChannel: false,
      );
    } catch (e) {
      return ScoreSubmissionResult(
        submitted: false,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<LeaderboardFetchResult> loadLeaderboard({
    required LeaderboardTimeSpan timeSpan,
    int limit = 100,
    bool forceReload = false,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.notConfigured,
        hasPlatformChannel: false,
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'loadLeaderboard',
        <String, Object>{
          'timeSpan': timeSpan.wireValue,
          'limit': limit,
          'forceReload': forceReload,
        },
      );
      if (raw == null) {
        return const LeaderboardFetchResult(
          status: LeaderboardLoadStatus.error,
          hasPlatformChannel: false,
        );
      }

      final statusWire = (raw['status'] ?? 'error').toString();
      final status = switch (statusWire) {
        'loaded' => LeaderboardLoadStatus.loaded,
        'offline' => LeaderboardLoadStatus.offline,
        'unauthenticated' => LeaderboardLoadStatus.unauthenticated,
        'not_configured' => LeaderboardLoadStatus.notConfigured,
        _ => LeaderboardLoadStatus.error,
      };

      LeaderboardPlayerProfile? playerProfile;
      final rawPlayer = raw['currentPlayer'];
      if (rawPlayer is Map) {
        playerProfile = LeaderboardPlayerProfile(
          playerId: (rawPlayer['playerId'] ?? '').toString(),
          displayName: (rawPlayer['displayName'] ?? '').toString(),
          avatarBytes: _decodeAvatar(rawPlayer['avatarBase64']),
          isAuthenticated: raw['isAuthenticated'] == true,
          isConfigured: raw['configured'] == true,
          hasPlatformChannel: true,
        );
      }

      final rawEntries = raw['entries'];
      final parsedEntries = <LeaderboardEntry>[];
      if (rawEntries is List) {
        for (final item in rawEntries) {
          if (item is Map) {
            parsedEntries.add(_parseEntry(item, currentPlayerId: playerProfile?.playerId ?? ''));
          }
        }
      }

      LeaderboardEntry? myEntry;
      final rawMyEntry = raw['myEntry'];
      if (rawMyEntry is Map) {
        myEntry = _parseEntry(
          rawMyEntry,
          currentPlayerId: playerProfile?.playerId ?? '',
          forceCurrentPlayer: true,
        );
      }

      return LeaderboardFetchResult(
        status: status,
        configured: raw['configured'] == true,
        isAuthenticated: raw['isAuthenticated'] == true,
        hasPlatformChannel: true,
        hasNetwork: raw['hasNetwork'] != false,
        currentPlayer: playerProfile,
        entries: parsedEntries,
        myEntry: myEntry,
        errorMessage: raw['errorMessage']?.toString(),
      );
    } on MissingPluginException {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.notConfigured,
        configured: false,
        hasPlatformChannel: false,
      );
    } catch (e) {
      return LeaderboardFetchResult(
        status: LeaderboardLoadStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  LeaderboardEntry _parseEntry(
    Map<dynamic, dynamic> map, {
    required String currentPlayerId,
    bool forceCurrentPlayer = false,
  }) {
    final pid = (map['playerId'] ?? '').toString();
    final rankVal = (map['rank'] as num?)?.toInt();
    final rawScore = (map['score'] as num?)?.toInt() ?? 0;
    final formattedScore =
        (map['formattedScore'] ?? formatScore(rawScore)).toString();
    final displayRank =
        (map['displayRank'] ?? (rankVal != null ? '#$rankVal' : '')).toString();
    return LeaderboardEntry(
      playerId: pid,
      displayName: (map['displayName'] ?? 'Player').toString(),
      rank: (rankVal != null && rankVal > 0) ? rankVal : null,
      displayRank: displayRank,
      score: rawScore,
      formattedScore: formattedScore,
      avatarBytes: _decodeAvatar(map['avatarBase64']),
      isCurrentPlayer:
          forceCurrentPlayer || (currentPlayerId.isNotEmpty && pid == currentPlayerId),
    );
  }

  static Uint8List? _decodeAvatar(dynamic raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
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

/// Manages Google Play Games Services identity, account switching, offline
/// score queuing, duplicate protection, and strictly score-ordered rankings.
class LeaderboardService {
  LeaderboardService({
    required StorageService storageService,
    PlayGamesBackend? backend,
    DateTime Function()? clock,
  })  : _storage = storageService,
        _backend = backend ?? MethodChannelPlayGamesBackend(),
        _clock = clock ?? DateTime.now;

  final StorageService _storage;
  final PlayGamesBackend _backend;
  final DateTime Function() _clock;

  Future<bool>? _flushInFlight;
  Future<PlayGamesAuthResult>? _authInFlight;

  int get pendingScore => _storage.getPendingLeaderboardScore();
  int get submittedBestScore => _storage.getSubmittedBestLeaderboardScore();
  bool get hasCompletedNameSetup => _storage.getNameSetupCompleted();
  String get savedLocalDisplayName => _storage.getPlayerDisplayName();
  String get savedGpgsPlayerId => _storage.getGpgsPlayerId();

  String _todayUtcKey() {
    final now = _clock().toUtc();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  /// Synchronizes player identity from Play Games and detects account switches.
  Future<(LeaderboardPlayerProfile profile, bool accountSwitched, bool needsNamePrompt)>
      initializeOrRefreshIdentity({bool interactiveSignIn = false}) async {
    await _storage.init();

    final auth = interactiveSignIn
        ? await _backend.signIn()
        : await (_authInFlight ??= _backend.checkAuthStatus().whenComplete(() {
            _authInFlight = null;
          }));

    final storedPlayerId = _storage.getGpgsPlayerId();
    final localFallbackName = _storage.getPlayerDisplayName().trim();
    var accountSwitched = false;

    if (auth.isAuthenticated && auth.playerId.isNotEmpty) {
      if (storedPlayerId.isNotEmpty && storedPlayerId != auth.playerId) {
        accountSwitched = true;
        await _resetAccountScopedSubmissionCache();
      }
      await _storage.setGpgsPlayerId(auth.playerId);

      final gpgsName = auth.displayName.trim();
      if (gpgsName.isNotEmpty) {
        // Authoritative Play Games name always supersedes local fallback cleanly.
        await _storage.setPlayerDisplayName(gpgsName);
        await _storage.setNameSetupCompleted(true);
        return (
          LeaderboardPlayerProfile(
            playerId: auth.playerId,
            displayName: gpgsName,
            avatarBytes: auth.avatarBytes,
            isAuthenticated: true,
            isConfigured: auth.configured,
            hasPlatformChannel: auth.hasPlatformChannel,
            isLocalFallbackName: false,
          ),
          accountSwitched,
          false,
        );
      }
    } else if (storedPlayerId.isNotEmpty && auth.configured && auth.hasPlatformChannel) {
      // Player signed out from GPGS account in Play Games settings.
      await _storage.setGpgsPlayerId('');
      await _resetAccountScopedSubmissionCache();
      accountSwitched = true;
    }

    final resolvedName = localFallbackName;
    final setupDone = _storage.getNameSetupCompleted() || resolvedName.isNotEmpty;
    final needsPrompt = auth.hasPlatformChannel && !setupDone && !auth.isAuthenticated;

    return (
      LeaderboardPlayerProfile(
        playerId: auth.playerId,
        displayName: resolvedName,
        avatarBytes: auth.avatarBytes,
        isAuthenticated: auth.isAuthenticated,
        isConfigured: auth.configured,
        hasPlatformChannel: auth.hasPlatformChannel,
        isLocalFallbackName: resolvedName.isNotEmpty,
      ),
      accountSwitched,
      needsPrompt,
    );
  }

  /// Persists one-time manual display name when Play Games profile is unavailable.
  Future<String> saveLocalDisplayName(String rawName) async {
    final cleaned = rawName.trim().replaceAll(RegExp(r'\s+'), ' ');
    final clipped = cleaned.length > 24 ? cleaned.substring(0, 24).trim() : cleaned;
    if (clipped.isEmpty) {
      throw ArgumentError('Display name cannot be empty.');
    }
    await _storage.setPlayerDisplayName(clipped);
    await _storage.setNameSetupCompleted(true);
    return clipped;
  }

  Future<void> _resetAccountScopedSubmissionCache() async {
    await _storage.setSubmittedBestLeaderboardScore(0);
    await _storage.setSubmittedDailyBest(dateKey: '', score: 0);
    await _storage.setPendingLeaderboardScore(0);
  }

  /// Queues/submits a valid completed game score without ever overwriting higher records.
  Future<ScoreSubmissionResult> submitCompletedRunScore(int finalScore) async {
    await _storage.init();
    if (finalScore <= 0) {
      return const ScoreSubmissionResult(
        submitted: false,
        errorCode: 'invalid_score',
      );
    }

    final bestAllTime = _storage.getSubmittedBestLeaderboardScore();
    final todayKey = _todayUtcKey();
    final storedDailyDate = _storage.getSubmittedDailyDate();
    final bestToday =
        storedDailyDate == todayKey ? _storage.getSubmittedDailyScore() : 0;

    // Avoid redundant/duplicate submission if score doesn't beat today's submitted score
    // or All-Time best already confirmed on Play Games.
    final pending = _storage.getPendingLeaderboardScore();
    final improvesAllTime = finalScore > bestAllTime;
    final improvesToday = finalScore > bestToday;
    final candidate = math.max(finalScore, pending);

    if (!improvesAllTime && !improvesToday && pending <= 0) {
      return ScoreSubmissionResult(
        submitted: false,
        rawScore: finalScore,
        formattedScore: MethodChannelPlayGamesBackend.formatScore(finalScore),
        errorCode: 'already_submitted_higher_or_equal',
      );
    }

    // Never overwrite a higher pending score with a lower score.
    await _storage.setPendingLeaderboardScore(candidate);

    final res = await _backend.submitScore(
      score: candidate,
      timeSpan: LeaderboardTimeSpan.allTime,
    );
    if (res.submitted) {
      await _recordConfirmedSubmission(candidate);
    }
    return res;
  }

  /// Retries any queued offline/unauthenticated high score once connectivity returns.
  Future<bool> flushPendingScore() {
    return _flushInFlight ??= _doFlushPending().whenComplete(() {
      _flushInFlight = null;
    });
  }

  Future<bool> _doFlushPending() async {
    await _storage.init();
    final pending = _storage.getPendingLeaderboardScore();
    if (pending <= 0) return false;

    final res = await _backend.submitScore(
      score: pending,
      timeSpan: LeaderboardTimeSpan.allTime,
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

  /// Loads global entries sorted strictly by highest score, removes duplicates,
  /// aligns "YOU" highlight cleanly, and preserves standalone personal rank.
  Future<LeaderboardFetchResult> loadGlobalLeaderboard({
    required LeaderboardTimeSpan timeSpan,
    int limit = 100,
    bool forceReload = false,
  }) async {
    await _storage.init();

    // Retry any queued offline score first so refreshed rankings stay up-to-date.
    await flushPendingScore();

    final raw = await _backend.loadLeaderboard(
      timeSpan: timeSpan,
      limit: limit,
      forceReload: forceReload,
    );

    if (raw.status != LeaderboardLoadStatus.loaded) {
      return raw;
    }

    final currentId = raw.currentPlayer?.playerId ?? _storage.getGpgsPlayerId();
    if (currentId.isNotEmpty) {
      final stored = _storage.getGpgsPlayerId();
      if (stored.isNotEmpty && stored != currentId) {
        await _resetAccountScopedSubmissionCache();
      }
      await _storage.setGpgsPlayerId(currentId);
    }

    final normalizedTop = normalizeAndRankEntries(
      raw.entries,
      currentPlayerId: currentId,
      maxEntries: limit,
    );

    // Match in-top-100 row or retain outside-top-100 personal position card cleanly.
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

  /// Enforces strictly descending score-based ordering, deduplication, and
  /// fair rank attribution (never elevating the current player above higher scores).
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
        // Tie-breaker: honor GPGS server rank ordering without synthetic current-user priority.
        final ra = a.rank ?? 1 << 30;
        final rb = b.rank ?? 1 << 30;
        final rankCmp = ra.compareTo(rb);
        if (rankCmp != 0) return rankCmp;
        return a.playerId.compareTo(b.playerId);
      });

    // Respect Play Games' tie ranks when already valid and monotonic;
    // normalize ranks if missing or out-of-order relative to descending score order.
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
              : MethodChannelPlayGamesBackend.formatScore(resolvedRank);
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
