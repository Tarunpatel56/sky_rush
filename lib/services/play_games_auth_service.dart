import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:games_services/games_services.dart' as gs;
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';

/// Pluggable authentication adapter wrapping `games_services` v2 Play Games Auth
/// and deterministic test doubles.
abstract class PlayGamesAuthBackend {
  Future<PlayGamesAuthResult> checkAuthStatus();
  Future<PlayGamesAuthResult> signIn();
}

/// Official `games_services` Play Games Services v2 authentication adapter.
class GamesServicesAuthBackend implements PlayGamesAuthBackend {
  const GamesServicesAuthBackend();

  static const MethodChannel _diagChannel = MethodChannel(
    'com.skyrush.sky_rush/app_config',
  );

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<Map<String, dynamic>> _fetchAndroidDiagnostics() async {
    if (!_isAndroid) return const <String, dynamic>{};
    try {
      final raw = await _diagChannel.invokeMapMethod<String, dynamic>(
        'getPlayGamesDiagnostics',
      );
      return raw ?? const <String, dynamic>{};
    } on MissingPluginException {
      return const <String, dynamic>{};
    } catch (e) {
      debugPrint('SkyRushAuth: diagnostics unavailable: $e');
      return const <String, dynamic>{};
    }
  }

  @override
  Future<PlayGamesAuthResult> checkAuthStatus() async {
    if (!_isAndroid) {
      return const PlayGamesAuthResult(
        configured: false,
        isAuthenticated: false,
        hasPlatformChannel: false,
        errorCode: 'unsupported_platform',
      );
    }

    try {
      final player = await _readPlayerSilently();
      if (player == null) {
        return const PlayGamesAuthResult(
          configured: true,
          isAuthenticated: false,
          hasPlatformChannel: true,
        );
      }
      return PlayGamesAuthResult(
        configured: true,
        isAuthenticated: true,
        hasPlatformChannel: true,
        hasNetwork: true,
        playerId: (player.playerID ?? '').trim(),
        displayName: player.displayName.trim(),
        avatarBytes: decodeBase64Avatar(player.iconImage),
      );
    } on MissingPluginException {
      return const PlayGamesAuthResult(
        configured: false,
        isAuthenticated: false,
        hasPlatformChannel: false,
      );
    } on PlatformException catch (e) {
      return _mapAuthException(e, wasInteractive: false);
    } catch (e) {
      return PlayGamesAuthResult(
        configured: true,
        isAuthenticated: false,
        hasPlatformChannel: true,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<PlayGamesAuthResult> signIn() async {
    if (!_isAndroid) {
      return const PlayGamesAuthResult(
        configured: false,
        isAuthenticated: false,
        hasPlatformChannel: false,
        errorCode: 'unsupported_platform',
        errorMessage: 'Google Play Games is only supported on Android.',
      );
    }

    try {
      // Skip synchronous base64 icon decode during sign-in so ImageManager URI
      // delays never block authentication; gamer profile name & ID load cleanly.
      await gs.GameAuth.signIn(ignoreImages: true);

      final player = await _readPlayerSilently();
      if (player == null) {
        // Fallback lookup via Player API if stream cache lagged by a frame.
        String? fallbackId;
        String? fallbackName;
        try {
          fallbackName = await gs.Player.getPlayerName();
          fallbackId = await gs.Player.getPlayerID();
        } catch (_) {}

        if ((fallbackName ?? '').trim().isNotEmpty ||
            (fallbackId ?? '').trim().isNotEmpty) {
          debugPrint(
            'SkyRushAuth: Play Games signIn succeeded via Player fallback.',
          );
          return PlayGamesAuthResult(
            configured: true,
            isAuthenticated: true,
            hasPlatformChannel: true,
            hasNetwork: true,
            playerId: (fallbackId ?? '').trim(),
            displayName: (fallbackName ?? '').trim(),
          );
        }

        final diag = await _fetchAndroidDiagnostics();
        debugPrint(
          'SkyRushAuth: signIn returned without player profile. diag=$diag',
        );
        return const PlayGamesAuthResult(
          configured: true,
          isAuthenticated: false,
          hasPlatformChannel: true,
          errorCode: 'profile_unavailable',
          errorMessage:
              'Signed in to Play Games, but your gamer profile could not be loaded. Verify Play Console credentials & SHA-1.',
        );
      }

      debugPrint('SkyRushAuth: Play Games signIn succeeded.');
      return PlayGamesAuthResult(
        configured: true,
        isAuthenticated: true,
        hasPlatformChannel: true,
        hasNetwork: true,
        playerId: (player.playerID ?? '').trim(),
        displayName: player.displayName.trim(),
        avatarBytes: decodeBase64Avatar(player.iconImage),
      );
    } on MissingPluginException {
      return const PlayGamesAuthResult(
        configured: false,
        isAuthenticated: false,
        hasPlatformChannel: false,
        errorCode: 'missing_plugin',
        errorMessage: 'Google Play Games Services plugin is not linked.',
      );
    } on PlatformException catch (e) {
      final diag = await _fetchAndroidDiagnostics();
      return _mapAuthException(e, wasInteractive: true, diagnostics: diag);
    } catch (e) {
      debugPrint('SkyRushAuth: unexpected signIn exception: $e');
      return PlayGamesAuthResult(
        configured: true,
        isAuthenticated: false,
        hasPlatformChannel: true,
        errorMessage: e.toString(),
      );
    }
  }

  Future<gs.PlayerData?> _readPlayerSilently() async {
    try {
      return await gs.GameAuth.player.first;
    } on MissingPluginException {
      rethrow;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  PlayGamesAuthResult _mapAuthException(
    PlatformException e, {
    required bool wasInteractive,
    Map<String, dynamic> diagnostics = const <String, dynamic>{},
  }) {
    final code = e.code.toLowerCase();
    final msg = (e.message ?? '').trim();
    final lowerMsg = msg.toLowerCase();

    final cancelled = code == 'operation_canceled' ||
        code.contains('cancel') ||
        lowerMsg.contains('cancel') ||
        lowerMsg.contains('12501');

    final gmsCode = diagnostics['gmsAvailabilityCode'] as int?;
    final gmsLabel = diagnostics['gmsAvailabilityLabel'] as String? ?? '';
    final rawAppStatus =
        (diagnostics['playGamesAppStatus'] as String?)?.trim().toLowerCase() ??
            '';
    final appStatus = switch (rawAppStatus) {
      'installed' ||
      'disabled' ||
      'missing' ||
      'visibility_restricted' =>
        rawAppStatus,
      _ => 'unknown',
    };
    final pkg = diagnostics['packageName'] as String? ?? AppConstants.packageId;
    final appId = diagnostics['manifestAppId'] as String? ?? '';
    final sha1 = diagnostics['signingSha1'] as String? ?? '';
    final nativeStatusCode = diagnostics['nativeStatusCode'] as int?;
    final nativeStatus = diagnostics['nativeStatus'] as String? ?? '';
    final nativeSummary = diagnostics['nativeErrorSummary'] as String? ?? '';

    final offline = nativeStatusCode == 7 ||
        lowerMsg.contains('network') ||
        lowerMsg.contains('offline') ||
        lowerMsg.contains('internet') ||
        lowerMsg.contains('connection') ||
        lowerMsg.contains('timeout') ||
        lowerMsg.contains('7:');

    if (wasInteractive) {
      debugPrint(
        'SkyRushAuth: PlatformException(code=$code, msg="$msg") '
        'pkg=$pkg appId=$appId sha1=$sha1 gms=$gmsLabel($gmsCode) '
        'pgaStatus=$appStatus nativeStatus=$nativeStatus($nativeStatusCode) '
        'nativeSummary="$nativeSummary"',
      );
    }

    String? resolvedMessage;
    if (cancelled) {
      resolvedMessage = 'Google Play Games sign-in was cancelled.';
    } else if (offline) {
      resolvedMessage = 'Offline. Check your internet connection and retry.';
    } else if (gmsCode != null && gmsCode != 0) {
      resolvedMessage =
          'Google Play Services is unavailable or outdated ($gmsLabel). Update Google Play Services and retry.';
    } else if (msg.isNotEmpty) {
      resolvedMessage = sha1.isNotEmpty ? '$msg (SHA-1: $sha1)' : msg;
    } else if (appStatus == 'missing') {
      resolvedMessage =
          'Google Play Games app is not installed on this device (auth code: $code). Install Google Play Games from Google Play Store and retry.';
    } else if (appStatus == 'disabled') {
      resolvedMessage =
          'Google Play Games app is disabled on this device. Enable Google Play Games in Settings and retry.';
    } else if (wasInteractive) {
      final shaNote = sha1.isNotEmpty ? ' Active SHA-1: $sha1.' : '';
      final appIdNote = (appId.isNotEmpty &&
              appId != AppConstants.playGamesProjectId)
          ? ' Manifest APP_ID="$appId" (expected ${AppConstants.playGamesProjectId}).'
          : '';
      final nativeNote =
          nativeStatus.isNotEmpty && nativeStatus != 'NOT_AUTHENTICATED'
              ? ' Native status: $nativeStatus.'
              : '';
      final statusNote = appStatus == 'installed'
          ? 'Play Games app is installed — verify Play Console OAuth SHA-1, Tester allowlist, and Play Games profile sign-in.'
          : 'Play Games app status: $appStatus (cannot confirm installation via PackageManager). Ensure Play Games is installed/signed in and verify Play Console OAuth SHA-1 & tester settings.';
      resolvedMessage =
          'Google Play Games authentication failed ($code). $statusNote$appIdNote$nativeNote$shaNote';
    }

    return PlayGamesAuthResult(
      configured: true,
      isAuthenticated: false,
      hasPlatformChannel: true,
      hasNetwork: !offline,
      cancelled: cancelled,
      errorCode: cancelled ? 'cancelled' : e.code,
      errorMessage: resolvedMessage,
    );
  }

  static Uint8List? decodeBase64Avatar(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return base64Decode(raw.replaceAll('\n', '').trim());
    } catch (_) {
      return null;
    }
  }
}

/// Manages optional Google Play Games Services v2 authentication cleanly,
/// keeping the official Play Games gamer identity strictly separate from
/// the player's local SkyRush nickname.
class PlayGamesAuthService {
  PlayGamesAuthService({
    required StorageService storageService,
    PlayGamesAuthBackend? backend,
  })  : _storage = storageService,
        _backend = backend ?? const GamesServicesAuthBackend();

  final StorageService _storage;
  final PlayGamesAuthBackend _backend;

  Future<PlayGamesAuthResult>? _silentCheckInFlight;
  String? _lastAuthError;
  LeaderboardPlayerProfile? _currentProfile;

  String? get lastAuthError => _lastAuthError;
  String get savedPlayerId => _storage.getGpgsPlayerId();
  String get savedGpgsDisplayName => _storage.getGpgsDisplayName();
  LeaderboardPlayerProfile? get currentProfile => _currentProfile;
  bool get isSignedOutManually => _storage.getGpgsManualSignOut();

  /// Silently checks Play Games auth without ever prompting guest players.
  Future<(LeaderboardPlayerProfile profile, bool accountSwitched, PlayGamesAuthResult raw)>
      checkSilentAuthStatus() async {
    await _storage.init();
    if (_storage.getGpgsManualSignOut()) {
      _lastAuthError = null;
      return _processAuthResult(
        const PlayGamesAuthResult(
          configured: true,
          isAuthenticated: false,
          hasPlatformChannel: true,
        ),
      );
    }
    final auth = await (_silentCheckInFlight ??=
        _backend.checkAuthStatus().whenComplete(() {
      _silentCheckInFlight = null;
    }));
    _lastAuthError = null;
    return _processAuthResult(auth);
  }

  /// Signs out locally inside SkyRush while preserving guest name & best score.
  Future<void> signOut() async {
    await _storage.init();
    await _storage.setGpgsManualSignOut(true);
    await _storage.setGpgsPlayerId('');
    await _storage.setGpgsDisplayName('');
    _lastAuthError = null;
    _currentProfile = const LeaderboardPlayerProfile(
      playerId: '',
      displayName: '',
      avatarBytes: null,
      isAuthenticated: false,
      isConfigured: true,
      hasPlatformChannel: true,
      isLocalFallbackName: false,
    );
  }

  /// Launches user-initiated Play Games sign-in and retrieves gamer profile.
  Future<(LeaderboardPlayerProfile profile, bool accountSwitched, PlayGamesAuthResult raw)>
      signIn() async {
    await _storage.init();
    final auth = await _backend.signIn();
    if (auth.isAuthenticated) {
      _lastAuthError = null;
    } else if (auth.cancelled) {
      _lastAuthError = (auth.errorMessage ?? '').trim().isNotEmpty
          ? auth.errorMessage!.trim()
          : 'Google Play Games sign-in was cancelled.';
    } else {
      _lastAuthError = (auth.errorMessage ?? '').trim().isNotEmpty
          ? auth.errorMessage!.trim()
          : (!auth.hasNetwork
              ? 'Offline. Check your internet connection and retry.'
              : 'Unable to sign in to Google Play Games.');
    }
    return _processAuthResult(auth);
  }

  Future<(LeaderboardPlayerProfile, bool, PlayGamesAuthResult)> _processAuthResult(
    PlayGamesAuthResult auth,
  ) async {
    final storedPlayerId = _storage.getGpgsPlayerId();
    var accountSwitched = false;

    if (auth.isAuthenticated) {
      await _storage.setGpgsManualSignOut(false);
      final incomingId = auth.playerId.trim();
      final incomingGamerName = auth.displayName.trim();

      if (incomingId.isNotEmpty) {
        if (storedPlayerId.isNotEmpty && storedPlayerId != incomingId) {
          accountSwitched = true;
        }
        await _storage.setGpgsPlayerId(incomingId);
      }
      if (incomingGamerName.isNotEmpty) {
        await _storage.setGpgsDisplayName(incomingGamerName);
      }

      // Official Play Games gamer profile remains completely separate from
      // the local SkyRush nickname stored under `keyPlayerDisplayName`.
      final resolvedGamerName = incomingGamerName.isNotEmpty
          ? incomingGamerName
          : _storage.getGpgsDisplayName();

      final profile = LeaderboardPlayerProfile(
        playerId: incomingId,
        displayName: resolvedGamerName.isNotEmpty ? resolvedGamerName : 'Play Games Player',
        avatarBytes: auth.avatarBytes,
        isAuthenticated: true,
        isConfigured: auth.configured,
        hasPlatformChannel: auth.hasPlatformChannel,
        isLocalFallbackName: false,
      );
      _currentProfile = profile;
      return (profile, accountSwitched, auth);
    }

    if (storedPlayerId.isNotEmpty && auth.configured && auth.hasPlatformChannel) {
      await _storage.setGpgsPlayerId('');
      await _storage.setGpgsDisplayName('');
      accountSwitched = true;
    }

    const guestProfile = LeaderboardPlayerProfile(
      playerId: '',
      displayName: '',
      avatarBytes: null,
      isAuthenticated: false,
      isConfigured: true,
      hasPlatformChannel: true,
      isLocalFallbackName: false,
    );
    _currentProfile = guestProfile;
    return (guestProfile, accountSwitched, auth);
  }
}
