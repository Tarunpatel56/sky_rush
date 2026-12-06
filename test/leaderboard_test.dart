import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/app/app.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/screens/gameplay/gameplay_screen.dart';
import 'package:sky_rush/screens/home/home_screen.dart';
import 'package:sky_rush/screens/leaderboard/leaderboard_screen.dart';
import 'package:sky_rush/screens/settings/settings_screen.dart';
import 'package:sky_rush/services/leaderboard_service.dart';
import 'package:sky_rush/services/play_games_auth_service.dart';
import 'package:sky_rush/widgets/animated_bird_widget.dart';

class _SilentAudio implements AudioPlayerHandle {
  @override
  Future<void> dispose() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> playAsset(String assetPath) async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> setPlayerMode(dynamic mode) async {}
  @override
  Future<void> setReleaseMode(dynamic mode) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> stop() async {}
}

class _NoopAdBackend implements AdBackend {
  @override
  Future<void> initializeSdk() async {}
  @override
  Future<bool> loadRewardedAd(String adUnitId) async => false;
  @override
  Future<AdShowResult> showRewardedAd() async =>
      const AdShowResult(shown: false, rewardGranted: false);
  @override
  Future<bool> loadInterstitialAd(String adUnitId) async => false;
  @override
  Future<bool> showInterstitialAd() async => false;
  @override
  void disposeInterstitial() {}
  @override
  void dispose() {}
}

class _NoopIapBackend extends IapBackend {
  final _ctrl = StreamController<List<StorePurchaseUpdate>>.broadcast();
  @override
  Stream<List<StorePurchaseUpdate>> get purchaseStream => _ctrl.stream;
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<StoreQueryOutput> queryProducts(Set<String> ids) async =>
      const StoreQueryOutput(products: [], notFoundIds: []);
  @override
  Future<bool> buyConsumable(StoreProductItem p) async => false;
  @override
  Future<bool> buyNonConsumable(StoreProductItem p) async => false;
  @override
  Future<void> completePurchase(StorePurchaseUpdate p) async {}
  @override
  Future<void> restorePurchases() async {}
  @override
  void dispose() => _ctrl.close();
}

final Uint8List _sampleAvatarPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeAuthBackend implements PlayGamesAuthBackend {
  bool configured = true;
  bool authenticated = true;
  bool hasNetwork = true;
  bool cancelledSignIn = false;
  String? authError;

  String currentPlayerId = 'gpgs_player_1';
  String currentDisplayName = 'SkyAce';
  Uint8List? currentAvatar = _sampleAvatarPng;
  int signInCalls = 0;

  @override
  Future<PlayGamesAuthResult> checkAuthStatus() async {
    return PlayGamesAuthResult(
      configured: configured,
      isAuthenticated: authenticated,
      hasPlatformChannel: true,
      hasNetwork: hasNetwork,
      playerId: authenticated ? currentPlayerId : '',
      displayName: authenticated ? currentDisplayName : '',
      avatarBytes: authenticated ? currentAvatar : null,
      errorMessage: authError,
    );
  }

  @override
  Future<PlayGamesAuthResult> signIn() async {
    signInCalls++;
    if (!hasNetwork) {
      return const PlayGamesAuthResult(
        configured: true,
        isAuthenticated: false,
        hasNetwork: false,
        errorMessage: 'Offline. Check your internet connection to sign in.',
      );
    }
    if (cancelledSignIn) {
      return const PlayGamesAuthResult(
        configured: true,
        isAuthenticated: false,
        cancelled: true,
        errorCode: 'cancelled',
      );
    }
    if (!authenticated && authError != null) {
      return PlayGamesAuthResult(
        configured: true,
        isAuthenticated: false,
        errorMessage: authError,
      );
    }
    authenticated = true;
    return checkAuthStatus();
  }
}

class _FakeLeaderboardBackend implements PlayGamesLeaderboardBackend {
  _FakeLeaderboardBackend(this._auth);

  final _FakeAuthBackend _auth;

  final List<(String leaderboardId, int score)> submittedScores = [];
  final List<String> openedLeaderboardIds = [];
  int showCalls = 0;
  LeaderboardLoadStatus forcedStatus = LeaderboardLoadStatus.loaded;
  List<LeaderboardEntry> rawEntries = const [];
  LeaderboardEntry? myEntryOverride;

  @override
  Future<ScoreSubmissionResult> submitScore({
    required String leaderboardId,
    required int score,
  }) async {
    if (!_auth.configured) {
      return const ScoreSubmissionResult(submitted: false, configured: false);
    }
    if (!_auth.hasNetwork) {
      return const ScoreSubmissionResult(submitted: false, offline: true);
    }
    if (!_auth.authenticated) {
      return const ScoreSubmissionResult(
        submitted: false,
        unauthenticated: true,
      );
    }
    submittedScores.add((leaderboardId, score));
    return ScoreSubmissionResult(
      submitted: true,
      rawScore: score,
      formattedScore: GamesServicesLeaderboardBackend.formatScore(score),
    );
  }

  @override
  Future<LeaderboardOpenResult> showLeaderboard({
    required String leaderboardId,
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
  }) async {
    if (!_auth.hasNetwork) {
      return const LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.offline,
        errorMessage: 'Connect to the internet to open the Global Leaderboard.',
      );
    }
    if (!_auth.authenticated) {
      return const LeaderboardOpenResult(
        outcome: LeaderboardOpenOutcome.unauthenticated,
        errorMessage: 'Please sign in with Google Play Games first.',
      );
    }
    showCalls++;
    openedLeaderboardIds.add(leaderboardId);
    return const LeaderboardOpenResult(outcome: LeaderboardOpenOutcome.opened);
  }

  @override
  Future<LeaderboardFetchResult> loadLeaderboard({
    required String leaderboardId,
    required LeaderboardTimeSpan timeSpan,
    int limit = 100,
    bool forceReload = false,
  }) async {
    if (!_auth.hasNetwork) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.offline,
        configured: true,
        hasNetwork: false,
      );
    }
    if (!_auth.authenticated) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.unauthenticated,
        configured: true,
        isAuthenticated: false,
      );
    }
    return LeaderboardFetchResult(
      status: forcedStatus,
      configured: true,
      isAuthenticated: true,
      hasNetwork: true,
      entries: rawEntries,
      myEntry: myEntryOverride,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
      'plugins.flutter.io/google_mobile_ads',
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null),
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('plugins.flutter.io/google_mobile_ads', null);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    Get.reset();
  });

  group('PlayGamesAuthService & LeaderboardService separation and rules', () {
    test('uses exact configured Play Games IDs cleanly', () {
      expect(AppConstants.playGamesProjectId, equals('473559285315'));
      expect(
        AppConstants.playGamesGlobalLeaderboardId,
        equals('Cgklw_zUkuQNEAIQAQ'),
      );
    });

    test(
      'GamesServicesAuthBackend distinguishes installed auth failure, visibility-restricted unknown status, missing app, and GMS unavailable cleanly',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        try {
          messenger.setMockMessageHandler('games_services', (message) async {
            final call = const StandardMethodCodec().decodeMethodCall(message);
            if (call.method == 'signIn') {
              return const StandardMethodCodec().encodeErrorEnvelope(
                code: 'failed_to_authenticate',
                message: '',
              );
            }
            return const StandardMethodCodec().encodeSuccessEnvelope(null);
          });

          // 1. Play Games app IS installed + failed_to_authenticate -> auth failure (never missing app!)
          messenger.setMockMessageHandler('com.skyrush.sky_rush/app_config', (
            message,
          ) async {
            final call = const StandardMethodCodec().decodeMethodCall(message);
            if (call.method == 'getPlayGamesDiagnostics') {
              return const StandardMethodCodec().encodeSuccessEnvelope(
                <String, dynamic>{
                  'packageName': 'com.skyrush.sky_rush',
                  'manifestAppId': '473559285315',
                  'signingSha1': '40:75:55:CE:E8:05:01:A9',
                  'gmsAvailabilityCode': 0,
                  'gmsAvailabilityLabel': 'SUCCESS',
                  'playGamesAppStatus': 'installed',
                  'playGamesAppInstalled': true,
                  'nativeIsAuthenticated': false,
                  'nativeStatus': 'NOT_AUTHENTICATED',
                },
              );
            }
            return const StandardMethodCodec().encodeSuccessEnvelope(null);
          });

          const backend = GamesServicesAuthBackend();
          final installedErr = await backend.signIn();
          expect(installedErr.isAuthenticated, isFalse);
          expect(installedErr.cancelled, isFalse);
          expect(installedErr.errorCode, equals('failed_to_authenticate'));
          expect(installedErr.errorMessage, contains('authentication failed'));
          expect(installedErr.errorMessage, contains('40:75:55:CE:E8:05:01:A9'));
          expect(
            installedErr.errorMessage,
            isNot(contains('not installed on this device')),
          );

          // 2. Visibility restricted / unknown -> never claims app is missing!
          messenger.setMockMessageHandler('com.skyrush.sky_rush/app_config', (
            message,
          ) async {
            return const StandardMethodCodec().encodeSuccessEnvelope(
              <String, dynamic>{
                'packageName': 'com.skyrush.sky_rush',
                'manifestAppId': '473559285315',
                'signingSha1': '40:75:55:CE:E8:05:01:A9',
                'gmsAvailabilityCode': 0,
                'gmsAvailabilityLabel': 'SUCCESS',
                'playGamesAppStatus': 'visibility_restricted',
                'playGamesAppInstalled': null,
                'nativeIsAuthenticated': false,
                'nativeStatus': 'NOT_AUTHENTICATED',
              },
            );
          });
          final restrictedRes = await backend.signIn();
          expect(restrictedRes.cancelled, isFalse);
          expect(restrictedRes.errorMessage, contains('visibility_restricted'));
          expect(
            restrictedRes.errorMessage,
            isNot(contains('not installed on this device')),
          );

          // 3. Genuinely missing when PackageManager visibility verified absent
          messenger.setMockMessageHandler('com.skyrush.sky_rush/app_config', (
            message,
          ) async {
            return const StandardMethodCodec().encodeSuccessEnvelope(
              <String, dynamic>{
                'packageName': 'com.skyrush.sky_rush',
                'manifestAppId': '473559285315',
                'signingSha1': '4A:C8:80:DB',
                'gmsAvailabilityCode': 0,
                'gmsAvailabilityLabel': 'SUCCESS',
                'playGamesAppStatus': 'missing',
                'playGamesAppInstalled': false,
                'nativeIsAuthenticated': false,
                'nativeStatus': 'NOT_AUTHENTICATED',
              },
            );
          });
          final noPgaRes = await backend.signIn();
          expect(noPgaRes.cancelled, isFalse);
          expect(
            noPgaRes.errorMessage,
            contains('Google Play Games app is not installed'),
          );

          // 4. Google Play Services unavailable or outdated
          messenger.setMockMessageHandler('com.skyrush.sky_rush/app_config', (
            message,
          ) async {
            return const StandardMethodCodec().encodeSuccessEnvelope(
              <String, dynamic>{
                'packageName': 'com.skyrush.sky_rush',
                'manifestAppId': '473559285315',
                'signingSha1': '40:75:55:CE:E8:05:01:A9',
                'gmsAvailabilityCode': 2,
                'gmsAvailabilityLabel': 'SERVICE_VERSION_UPDATE_REQUIRED',
                'playGamesAppStatus': 'unknown',
                'playGamesAppInstalled': null,
                'nativeIsAuthenticated': false,
                'nativeStatus': 'GMS_UNAVAILABLE',
              },
            );
          });
          final gmsOutdatedRes = await backend.signIn();
          expect(gmsOutdatedRes.cancelled, isFalse);
          expect(
            gmsOutdatedRes.errorMessage,
            contains('Google Play Services is unavailable or outdated'),
          );
          expect(
            gmsOutdatedRes.errorMessage,
            contains('SERVICE_VERSION_UPDATE_REQUIRED'),
          );
        } finally {
          messenger.setMockMessageHandler('games_services', null);
          messenger.setMockMessageHandler(
            'com.skyrush.sky_rush/app_config',
            null,
          );
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    test(
      'handles optional auth, cancellation, offline queue, no duplicate lower submissions, and account switch',
      () async {
        final storage = StorageService();
        await storage.init();
        final authBackend = _FakeAuthBackend()..authenticated = false;
        final lbBackend = _FakeLeaderboardBackend(authBackend);
        final authService = PlayGamesAuthService(
          storageService: storage,
          backend: authBackend,
        );
        final leaderboardService = LeaderboardService(
          storageService: storage,
          authService: authService,
          backend: lbBackend,
        );

        // Silent startup never triggers signIn UI
        final (silentProfile, _, _) = await authService.checkSilentAuthStatus();
        expect(silentProfile.isAuthenticated, isFalse);
        expect(authBackend.signInCalls, equals(0));

        // Sign-in cancellation reports an honest cancellation status and preserves guest mode
        authBackend.cancelledSignIn = true;
        final (cancelProf, _, cancelRaw) = await authService.signIn();
        expect(cancelRaw.cancelled, isTrue);
        expect(cancelProf.isAuthenticated, isFalse);
        expect(authService.lastAuthError, contains('cancelled'));

        // Successful sign-in retrieves player profile
        authBackend.cancelledSignIn = false;
        final (signedProf, _, _) = await authService.signIn();
        expect(signedProf.isAuthenticated, isTrue);
        expect(signedProf.displayName, equals('SkyAce'));

        // Offline submission preserves max pending score cleanly
        authBackend.hasNetwork = false;
        await leaderboardService.submitCompletedRunScore(500);
        await leaderboardService.submitCompletedRunScore(250);
        expect(leaderboardService.pendingScore, equals(500));
        expect(lbBackend.submittedScores, isEmpty);

        // Reconnect flushes pending score to exact Leaderboard ID once
        authBackend.hasNetwork = true;
        final flushed = await leaderboardService.flushPendingScore();
        expect(flushed, isTrue);
        expect(
          lbBackend.submittedScores,
          equals([(AppConstants.playGamesGlobalLeaderboardId, 500)]),
        );

        // Lower or equal scores never trigger duplicate submissions
        await leaderboardService.submitCompletedRunScore(500);
        await leaderboardService.submitCompletedRunScore(320);
        expect(lbBackend.submittedScores.length, equals(1));

        // Higher score submits cleanly
        await leaderboardService.submitCompletedRunScore(750);
        expect(
          lbBackend.submittedScores,
          equals([
            (AppConstants.playGamesGlobalLeaderboardId, 500),
            (AppConstants.playGamesGlobalLeaderboardId, 750),
          ]),
        );

        // Account switch resets prior account's submitted best cache cleanly
        authBackend.currentPlayerId = 'gpgs_player_2';
        authBackend.currentDisplayName = 'WingPro';
        final (_, switched, _) = await authService.checkSilentAuthStatus();
        expect(switched, isTrue);
        await leaderboardService.resetAccountScopedSubmissionCache();
        expect(leaderboardService.submittedBestScore, equals(0));

        await leaderboardService.submitCompletedRunScore(300);
        expect(
          lbBackend.submittedScores.last,
          equals((AppConstants.playGamesGlobalLeaderboardId, 300)),
        );

        // Local nickname remains strictly separate from Play Games gamer name
        await storage.setPlayerDisplayName('MyLocalNick');
        expect(storage.getPlayerDisplayName(), equals('MyLocalNick'));
        expect(storage.getGpgsDisplayName(), equals('WingPro'));

        // Non-cancellation auth error is surfaced loudly (never swallowed)
        authBackend.authenticated = false;
        authBackend.currentPlayerId = '';
        authBackend.authError = 'Sign-in failed (PLAY_GAMES_AUTH_ERROR).';
        final (errProf, _, errRaw) = await authService.signIn();
        expect(errProf.isAuthenticated, isFalse);
        expect(errRaw.cancelled, isFalse);
        expect(authService.lastAuthError, contains('PLAY_GAMES_AUTH_ERROR'));

        // Explicit sign-out keeps local name/score & stops silent re-login until user signs in
        authBackend.authenticated = true;
        authBackend.currentPlayerId = 'gpgs_player_2';
        await authService.signIn();
        await authService.signOut();
        expect(authService.isSignedOutManually, isTrue);
        final (afterOutProf, _, _) = await authService.checkSilentAuthStatus();
        expect(afterOutProf.isAuthenticated, isFalse);
        expect(storage.getPlayerDisplayName(), equals('MyLocalNick'));
      },
    );
  });

  group('Exclusive Leaderboard Sign-In, Settings Navigation & Minimal Layout', () {
    Future<void> pumpApp(
      WidgetTester tester, {
      required _FakeAuthBackend authBackend,
      required _FakeLeaderboardBackend lbBackend,
      Size surfaceSize = const Size(412, 892),
    }) async {
      SharedPreferences.setMockInitialValues({
        AppConstants.keyNameSetupCompleted: true,
        AppConstants.keyPlayerDisplayName: 'LocalHero',
      });
      tester.view.physicalSize = surfaceSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        SkyRushApp(
          storageService: StorageService(),
          audioManager: AudioManager(handleFactory: () => _SilentAudio()),
          adBackend: _NoopAdBackend(),
          iapBackend: _NoopIapBackend(),
          playGamesAuthBackend: authBackend,
          playGamesLeaderboardBackend: lbBackend,
          splashDuration: const Duration(milliseconds: 20),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 350));
    }

    List<LeaderboardEntry> sampleEntries({
      int count = 10,
      bool includeCurrentPlayer = false,
      String currentPlayerId = 'gpgs_guest_upgraded',
      String currentPlayerName = 'SkyAce',
    }) {
      return List<LeaderboardEntry>.generate(count, (i) {
        final rank = i + 1;
        final isMe = includeCurrentPlayer && rank == 2;
        final score = 100 - i * 4;
        return LeaderboardEntry(
          rank: rank,
          displayRank: '#$rank',
          score: score,
          formattedScore: '$score',
          playerId: isMe ? currentPlayerId : 'pilot_$rank',
          displayName: isMe ? currentPlayerName : 'Pilot $rank',
          isCurrentPlayer: isMe,
        );
      });
    }

    testWidgets(
      'removes Leaderboard from Home/GameOver, opens only via Settings, enforces A->B->C->D layout, submits score, shows real rank #125 & sign-out',
      (tester) async {
        final auth = _FakeAuthBackend()
          ..authenticated = false
          ..currentPlayerId = 'gpgs_guest_upgraded'
          ..currentDisplayName = 'SkyAce';
        final lb = _FakeLeaderboardBackend(auth)
          ..rawEntries = sampleEntries(count: 10, includeCurrentPlayer: false)
          ..myEntryOverride = const LeaderboardEntry(
            playerId: 'gpgs_guest_upgraded',
            displayName: 'SkyAce',
            rank: 125,
            displayRank: '#125',
            score: 14,
            formattedScore: '14',
            isCurrentPlayer: true,
          );

        await pumpApp(tester, authBackend: auth, lbBackend: lb);

        // Home screen has NO Leaderboard button and NO Play Games sign-in
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text('LEADERBOARD'), findsNothing);
        expect(find.text('Sign in with Google Play Games'), findsNothing);
        expect(auth.signInCalls, equals(0));

        // Play as guest, score 14, verify Game Over also has NO Leaderboard or Sign-In buttons
        await tester.tap(find.text('PLAY'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(GameplayScreen), findsOneWidget);

        final gameCtrl = Get.find<GameController>();
        final settings = Get.find<SettingsController>();
        gameCtrl.startPlaying();
        for (var i = 0; i < 14; i++) {
          gameCtrl.incrementScore();
        }
        await gameCtrl.triggerGameOver();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(settings.bestScore.value, equals(14));
        expect(lb.submittedScores, isEmpty);
        expect(find.text('GAME OVER'), findsOneWidget);
        expect(find.text('LEADERBOARD'), findsNothing);
        expect(find.text('Sign in with Google Play Games'), findsNothing);

        // Return Home -> navigate into Settings -> open Global Leaderboard
        await tester.tap(find.text('HOME'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(HomeScreen), findsOneWidget);

        await tester.tap(find.text('SETTINGS'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(SettingsScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('settings_leaderboard_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(LeaderboardScreen), findsOneWidget);

        // Removed legacy clutter strings must NOT exist
        expect(find.text('GUEST PROFILE (LOCAL)'), findsNothing);
        expect(find.text('Global Rankings Locked'), findsNothing);
        expect(find.textContaining('Use Sign In above'), findsNothing);
        expect(find.text('RETRY STATUS CHECK'), findsNothing);
        expect(find.textContaining('Local vs'), findsNothing);

        // Exact layout order A (Player Header) -> B (Player Rank) -> C (Previous Best) -> D (Sign In)
        expect(
          find.descendant(
            of: find.byKey(const Key('leaderboard_player_header')),
            matching: find.byType(AnimatedBirdWidget),
          ),
          findsOneWidget,
        );
        expect(find.text('LocalHero'), findsOneWidget);
        expect(
          (tester.widget<Text>(find.byKey(const Key('leaderboard_rank_value'))))
              .data,
          equals('--'),
        );
        expect(
          (tester.widget<Text>(
            find.byKey(const Key('leaderboard_best_score_value')),
          )).data,
          equals('14'),
        );
        expect(find.text('Sign in with Google Play Games'), findsOneWidget);

        final headerTop = tester
            .getTopLeft(find.byKey(const Key('leaderboard_player_header')))
            .dy;
        final rankTop = tester
            .getTopLeft(find.byKey(const Key('leaderboard_rank_card')))
            .dy;
        final bestTop = tester
            .getTopLeft(find.byKey(const Key('leaderboard_best_score_card')))
            .dy;
        final signInTop = tester
            .getTopLeft(find.byKey(const Key('leaderboard_sign_in_button')))
            .dy;
        expect(headerTop, lessThan(rankTop));
        expect(rankTop, lessThan(bestTop));
        expect(bestTop, lessThan(signInTop));

        // Tap bottom Sign in with Google Play Games -> submits 14, updates name & rank #125
        await tester.tap(find.byKey(const Key('leaderboard_sign_in_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(auth.signInCalls, equals(1));
        expect(
          lb.submittedScores,
          equals([(AppConstants.playGamesGlobalLeaderboardId, 14)]),
        );
        expect(find.text('SkyAce'), findsWidgets);
        expect(find.text('#125'), findsWidgets);
        expect(
          (tester.widget<Text>(find.byKey(const Key('leaderboard_rank_value'))))
              .data,
          equals('#125'),
        );
        expect(find.text('Pilot 1'), findsOneWidget);
        expect(find.text('Sign in with Google Play Games'), findsNothing);
        expect(
          find.byKey(const Key('leaderboard_account_bar')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('leaderboard_sign_out_button')),
          findsOneWidget,
        );

        // Error + offline retry recovery cleanly
        lb.forcedStatus = LeaderboardLoadStatus.error;
        await tester.tap(find.byKey(const Key('leaderboard_refresh_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('RETRY'), findsOneWidget);

        auth.hasNetwork = false;
        await tester.tap(find.text('RETRY'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.textContaining('Offline'), findsWidgets);

        auth.hasNetwork = true;
        lb.forcedStatus = LeaderboardLoadStatus.loaded;
        await tester.tap(find.text('RETRY'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Pilot 1'), findsOneWidget);

        // Sign out replaces account bar with Sign in button, clears rank to '--', keeps local best '14'
        await tester.tap(find.byKey(const Key('leaderboard_sign_out_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          (tester.widget<Text>(find.byKey(const Key('leaderboard_rank_value'))))
              .data,
          equals('--'),
        );
        expect(
          (tester.widget<Text>(
            find.byKey(const Key('leaderboard_best_score_value')),
          )).data,
          equals('14'),
        );
        expect(find.text('Sign in with Google Play Games'), findsOneWidget);
      },
    );

    testWidgets(
      'handles Game Over submission dedup and compact 320x568 / 800x1280 layouts without overflow',
      (tester) async {
        final auth = _FakeAuthBackend()..authenticated = true;
        final lb = _FakeLeaderboardBackend(auth)
          ..rawEntries = sampleEntries(count: 10, includeCurrentPlayer: true);

        await pumpApp(
          tester,
          authBackend: auth,
          lbBackend: lb,
          surfaceSize: const Size(320, 568),
        );
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text('LEADERBOARD'), findsNothing);
        expect(tester.takeException(), isNull);

        // Open Leaderboard from Settings on compact 320x568 screen with zero overflow
        await tester.ensureVisible(find.text('SETTINGS'));
        await tester.pump();
        await tester.tap(find.text('SETTINGS'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const Key('settings_leaderboard_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(LeaderboardScreen), findsOneWidget);
        expect(find.text('SkyAce'), findsWidgets);
        expect(find.text('#2'), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        // Signed-in run completes with 20 -> submits 20 once after Game Over
        await tester.ensureVisible(find.text('PLAY'));
        await tester.pump();
        await tester.tap(find.text('PLAY'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final gameCtrl = Get.find<GameController>();
        gameCtrl.startPlaying();
        for (var i = 0; i < 20; i++) {
          gameCtrl.incrementScore();
        }
        await gameCtrl.triggerGameOver();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          lb.submittedScores,
          equals([(AppConstants.playGamesGlobalLeaderboardId, 20)]),
        );
        expect(tester.takeException(), isNull);

        // Replay lower score (8) -> NOT submitted over 20!
        await tester.ensureVisible(find.text('PLAY AGAIN'));
        await tester.pump();
        await tester.tap(find.text('PLAY AGAIN'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        gameCtrl.startPlaying();
        for (var i = 0; i < 8; i++) {
          gameCtrl.incrementScore();
        }
        await gameCtrl.triggerGameOver();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(lb.submittedScores.length, equals(1));

        // Verify tablet viewport layout cleanly
        tester.view.physicalSize = const Size(800, 1280);
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
