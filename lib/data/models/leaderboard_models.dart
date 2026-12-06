import 'dart:typed_data';

/// Time-window filters matching Google Play Games Services Leaderboard variants.
enum LeaderboardTimeSpan {
  daily(wireValue: 'daily', label: 'DAILY'),
  weekly(wireValue: 'weekly', label: 'WEEKLY'),
  allTime(wireValue: 'allTime', label: 'ALL TIME');

  const LeaderboardTimeSpan({
    required this.wireValue,
    required this.label,
  });

  final String wireValue;
  final String label;
}

/// High-level state of a global leaderboard fetch cycle.
enum LeaderboardLoadStatus {
  initial,
  loading,
  loaded,
  empty,
  offline,
  unauthenticated,
  notConfigured,
  error,
}

/// Authenticated GPGS identity paired with optional one-time local display fallback.
class LeaderboardPlayerProfile {
  const LeaderboardPlayerProfile({
    required this.playerId,
    required this.displayName,
    this.avatarBytes,
    this.isAuthenticated = false,
    this.isConfigured = false,
    this.hasPlatformChannel = false,
    this.isLocalFallbackName = false,
  });

  final String playerId;
  final String displayName;
  final Uint8List? avatarBytes;
  final bool isAuthenticated;
  final bool isConfigured;
  final bool hasPlatformChannel;
  final bool isLocalFallbackName;

  bool get hasValidName => displayName.trim().isNotEmpty;

  LeaderboardPlayerProfile copyWith({
    String? playerId,
    String? displayName,
    Uint8List? avatarBytes,
    bool clearAvatar = false,
    bool? isAuthenticated,
    bool? isConfigured,
    bool? hasPlatformChannel,
    bool? isLocalFallbackName,
  }) {
    return LeaderboardPlayerProfile(
      playerId: playerId ?? this.playerId,
      displayName: displayName ?? this.displayName,
      avatarBytes: clearAvatar ? null : (avatarBytes ?? this.avatarBytes),
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isConfigured: isConfigured ?? this.isConfigured,
      hasPlatformChannel: hasPlatformChannel ?? this.hasPlatformChannel,
      isLocalFallbackName: isLocalFallbackName ?? this.isLocalFallbackName,
    );
  }
}

/// Single ranked row on the Global Leaderboard or in the My Position sticky card.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.playerId,
    required this.displayName,
    required this.rank,
    required this.displayRank,
    required this.score,
    required this.formattedScore,
    this.avatarBytes,
    this.isCurrentPlayer = false,
  });

  final String playerId;
  final String displayName;

  /// Actual rank returned by Google Play Games Services (`null` if unavailable).
  final int? rank;
  final String displayRank;
  final int score;
  final String formattedScore;
  final Uint8List? avatarBytes;
  final bool isCurrentPlayer;

  LeaderboardEntry copyWith({
    int? rank,
    String? displayRank,
    bool? isCurrentPlayer,
    Uint8List? avatarBytes,
  }) {
    return LeaderboardEntry(
      playerId: playerId,
      displayName: displayName,
      rank: rank ?? this.rank,
      displayRank: displayRank ?? this.displayRank,
      score: score,
      formattedScore: formattedScore,
      avatarBytes: avatarBytes ?? this.avatarBytes,
      isCurrentPlayer: isCurrentPlayer ?? this.isCurrentPlayer,
    );
  }
}

/// Result returned from Play Games Services auth / profile probes.
class PlayGamesAuthResult {
  const PlayGamesAuthResult({
    required this.configured,
    required this.isAuthenticated,
    this.hasPlatformChannel = true,
    this.hasNetwork = true,
    this.cancelled = false,
    this.playerId = '',
    this.displayName = '',
    this.avatarBytes,
    this.errorCode,
    this.errorMessage,
  });

  final bool configured;
  final bool isAuthenticated;
  final bool hasPlatformChannel;
  final bool hasNetwork;
  final bool cancelled;
  final String playerId;
  final String displayName;
  final Uint8List? avatarBytes;
  final String? errorCode;
  final String? errorMessage;
}

/// Result returned after submitting a completed run score to GPGS.
class ScoreSubmissionResult {
  const ScoreSubmissionResult({
    required this.submitted,
    this.configured = true,
    this.offline = false,
    this.unauthenticated = false,
    this.hasPlatformChannel = true,
    this.rawScore = 0,
    this.formattedScore = '0',
    this.isNewBest = false,
    this.errorCode,
    this.errorMessage,
  });

  final bool submitted;
  final bool configured;
  final bool offline;
  final bool unauthenticated;
  final bool hasPlatformChannel;
  final int rawScore;
  final String formattedScore;
  final bool isNewBest;
  final String? errorCode;
  final String? errorMessage;
}

/// Combined Top-N global entries plus signed-in player's standalone position.
class LeaderboardFetchResult {
  const LeaderboardFetchResult({
    required this.status,
    this.configured = false,
    this.isAuthenticated = false,
    this.hasPlatformChannel = true,
    this.hasNetwork = true,
    this.currentPlayer,
    this.entries = const [],
    this.myEntry,
    this.errorMessage,
  });

  final LeaderboardLoadStatus status;
  final bool configured;
  final bool isAuthenticated;
  final bool hasPlatformChannel;
  final bool hasNetwork;
  final LeaderboardPlayerProfile? currentPlayer;
  final List<LeaderboardEntry> entries;
  final LeaderboardEntry? myEntry;
  final String? errorMessage;
}

/// Outcome of requesting the official Google Play Games leaderboard overlay.
enum LeaderboardOpenOutcome {
  opened,
  unauthenticated,
  offline,
  notConfigured,
  error,
}

/// Result returned when opening the official Play Games leaderboard UI.
class LeaderboardOpenResult {
  const LeaderboardOpenResult({
    required this.outcome,
    this.errorMessage,
  });

  final LeaderboardOpenOutcome outcome;
  final String? errorMessage;

  bool get isOpened => outcome == LeaderboardOpenOutcome.opened;
}
