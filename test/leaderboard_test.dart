import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/app/app.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/leaderboard_controller.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/data/models/leaderboard_models.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/screens/home/home_screen.dart';
import 'package:sky_rush/screens/leaderboard/leaderboard_screen.dart';
import 'package:sky_rush/screens/leaderboard/player_name_setup_dialog.dart';
import 'package:sky_rush/services/leaderboard_service.dart';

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

// Valid 1x1 transparent PNG bytes so Image.memory decodes cleanly in widget tests
final Uint8List _sampleAvatarPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakePlayGamesBackend implements PlayGamesBackend {
  bool configured = true;
  bool authenticated = true;
  bool hasNetwork = true;
  bool cancelledSignIn = false;
  String? authError;

  String currentPlayerId = 'gpgs_player_1';
  String currentDisplayName = 'SkyAce';
  Uint8List? currentAvatar = _sampleAvatarPng;

  LeaderboardLoadStatus forcedStatus = LeaderboardLoadStatus.loaded;
  List<LeaderboardEntry> rawEntries = const [];
  LeaderboardEntry? rawMyEntry;

  final List<int> submittedScores = [];
  int loadCalls = 0;
  LeaderboardTimeSpan? lastRequestedSpan;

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
    if (!configured) {
      return const PlayGamesAuthResult(
        configured: false,
        isAuthenticated: false,
        errorCode: 'not_configured',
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

  @override
  Future<ScoreSubmissionResult> submitScore({
    required int score,
    LeaderboardTimeSpan timeSpan = LeaderboardTimeSpan.allTime,
  }) async {
    if (!configured) {
      return const ScoreSubmissionResult(submitted: false, configured: false);
    }
    if (!hasNetwork) {
      return const ScoreSubmissionResult(submitted: false, offline: true);
    }
    if (!authenticated) {
      return const ScoreSubmissionResult(
        submitted: false,
        unauthenticated: true,
      );
    }
    submittedScores.add(score);
    return ScoreSubmissionResult(
      submitted: true,
      rawScore: score,
      formattedScore: MethodChannelPlayGamesBackend.formatScore(score),
      isNewBest: true,
    );
  }

  @override
  Future<LeaderboardFetchResult> loadLeaderboard({
    required LeaderboardTimeSpan timeSpan,
    int limit = 100,
    bool forceReload = false,
  }) async {
    loadCalls++;
    lastRequestedSpan = timeSpan;

    if (!configured) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.notConfigured,
        configured: false,
      );
    }
    if (!hasNetwork) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.offline,
        configured: true,
        hasNetwork: false,
      );
    }
    if (!authenticated) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.unauthenticated,
        configured: true,
        isAuthenticated: false,
      );
    }
    if (forcedStatus == LeaderboardLoadStatus.error) {
      return const LeaderboardFetchResult(
        status: LeaderboardLoadStatus.error,
        configured: true,
        isAuthenticated: true,
        errorMessage: 'Play Games network error',
      );
    }

    return LeaderboardFetchResult(
      status: forcedStatus,
      configured: true,
      isAuthenticated: true,
      hasNetwork: true,
      currentPlayer: LeaderboardPlayerProfile(
        playerId: currentPlayerId,
        displayName: currentDisplayName,
        avatarBytes: currentAvatar,
        isAuthenticated: true,
        isConfigured: true,
        hasPlatformChannel: true,
      ),
      entries: rawEntries,
      myEntry: rawMyEntry,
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

  group('LeaderboardService score ranking, deduplication & offline queue', () {
    test(
      'sorts strictly by highest score descending, respects equal-score ties, deduplicates, and never elevates current user',
      () {
        final raw = [
          // Intentional wrong order + duplicate + current player with lower score
          LeaderboardEntry(
            playerId: 'me_1',
            displayName: 'CurrentPlayer',
            rank: 1, // Deliberately corrupted rank to verify enforcement
            displayRank: '1',
            score: 1200,
            formattedScore: '1,200',
          ),
          const LeaderboardEntry(
            playerId: 'p2',
            displayName: 'Player B',
            rank: 3,
            displayRank: '3',
            score: 22400,
            formattedScore: '22,400',
          ),
          const LeaderboardEntry(
            playerId: 'p1',
            displayName: 'Player A',
            rank: 2,
            displayRank: '2',
            score: 25600,
            formattedScore: '25,600',
          ),
          const LeaderboardEntry(
            playerId: 'p2', // Duplicate entry with lower stale score
            displayName: 'Player B',
            rank: 5,
            displayRank: '5',
            score: 18000,
            formattedScore: '18,000',
          ),
          const LeaderboardEntry(
            playerId: 'p3_a',
            displayName: 'Tie First',
            rank: 3,
            displayRank: '3',
            score: 19800,
            formattedScore: '19,800',
          ),
          const LeaderboardEntry(
            playerId: 'p3_b',
            displayName: 'Tie Second',
            rank: 3,
            displayRank: '3',
            score: 19800,
            formattedScore: '19,800',
          ),
        ];

        final ranked = LeaderboardService.normalizeAndRankEntries(
          raw,
          currentPlayerId: 'me_1',
        );

        // No duplicates: 5 unique players
        expect(ranked.length, equals(5));
        expect(ranked[0].playerId, equals('p1'));
        expect(ranked[0].rank, equals(1));
        expect(ranked[0].score, equals(25600));

        expect(ranked[1].playerId, equals('p2'));
        expect(ranked[1].rank, equals(2));
        expect(ranked[1].score, equals(22400));

        // Equal-score tie gets tied rank #3 cleanly
        expect(ranked[2].score, equals(19800));
        expect(ranked[3].score, equals(19800));
        expect(ranked[2].rank, equals(3));
        expect(ranked[3].rank, equals(3));

        // Current player with 1,200 is strictly last (never prioritized above higher scores)
        expect(ranked[4].playerId, equals('me_1'));
        expect(ranked[4].isCurrentPlayer, isTrue);
        expect(ranked[4].rank, equals(5));

        // Now current player legitimately beats #1 with 30,000 -> rises to Rank #1
        final updated = LeaderboardService.normalizeAndRankEntries(
          [
            ...raw,
            const LeaderboardEntry(
              playerId: 'me_1',
              displayName: 'CurrentPlayer',
              rank: 1,
              displayRank: '1',
              score: 30000,
              formattedScore: '30,000',
            ),
          ],
          currentPlayerId: 'me_1',
        );
        expect(updated.first.playerId, equals('me_1'));
        expect(updated.first.rank, equals(1));
        expect(updated.first.score, equals(30000));
        expect(updated[1].playerId, equals('p1'));
        expect(updated[1].rank, equals(2));
      },
    );

    test(
      'queues offline scores preserving max high score, avoids duplicates, and handles account switching',
      () async {
        final storage = StorageService();
        await storage.init();
        final backend = _FakePlayGamesBackend();
        final service = LeaderboardService(
          storageService: storage,
          backend: backend,
          clock: () => DateTime.utc(2026, 12, 6, 12, 0),
        );

        await service.initializeOrRefreshIdentity();

        // Invalid 0 score never submitted
        final zeroRes = await service.submitCompletedRunScore(0);
        expect(zeroRes.submitted, isFalse);
        expect(backend.submittedScores, isEmpty);

        // Offline: 500 queued cleanly, subsequent lower 200 does NOT overwrite 500!
        backend.hasNetwork = false;
        await service.submitCompletedRunScore(500);
        await service.submitCompletedRunScore(200);
        expect(service.pendingScore, equals(500));
        expect(backend.submittedScores, isEmpty);

        // Higher offline score 750 updates queue upward cleanly
        await service.submitCompletedRunScore(750);
        expect(service.pendingScore, equals(750));

        // Online returns -> flushes pending 750 once; duplicate 750 skipped afterward
        backend.hasNetwork = true;
        final flushed = await service.flushPendingScore();
        expect(flushed, isTrue);
        expect(service.pendingScore, equals(0));
        expect(service.submittedBestScore, equals(750));
        expect(backend.submittedScores, equals([750]));

        final dup = await service.submitCompletedRunScore(750);
        expect(dup.submitted, isFalse);
        expect(backend.submittedScores, equals([750]));

        // Account switches to another GPGS player -> resets previous player's submission state
        backend.currentPlayerId = 'gpgs_player_2';
        backend.currentDisplayName = 'CloudRider';
        final (newProfile, switched, needsPrompt) =
            await service.initializeOrRefreshIdentity();
        expect(switched, isTrue);
        expect(needsPrompt, isFalse);
        expect(newProfile.playerId, equals('gpgs_player_2'));
        expect(newProfile.displayName, equals('CloudRider'));
        expect(service.submittedBestScore, equals(0));

        // New player can cleanly submit score on their own account
        await service.submitCompletedRunScore(300);
        expect(backend.submittedScores, equals([750, 300]));
      },
    );
  });

  group('Player name setup & Global Leaderboard UI', () {
    Future<_FakePlayGamesBackend> pumpWithPlayGames(
      WidgetTester tester, {
      required _FakePlayGamesBackend backend,
      Size surfaceSize = const Size(412, 892),
    }) async {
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
          playGamesBackend: backend,
          splashDuration: const Duration(milliseconds: 20),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 350));
      return backend;
    }

    testWidgets(
      'skips name dialog automatically when Play Games provides valid profile name',
      (tester) async {
        final signedInBackend = _FakePlayGamesBackend()
          ..authenticated = true
          ..currentPlayerId = 'gpgs_99'
          ..currentDisplayName = 'RealPlayGamesHero';
        await pumpWithPlayGames(tester, backend: signedInBackend);

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.byType(PlayerNameSetupDialog), findsNothing);
        expect(
          Get.find<LeaderboardController>().profile.value.displayName,
          equals('RealPlayGamesHero'),
        );
      },
    );

    testWidgets(
      'shows one-time display name setup when GPGS profile name is unavailable and saves locally',
      (tester) async {
        final guestBackend = _FakePlayGamesBackend()
          ..authenticated = false
          ..currentPlayerId = ''
          ..currentDisplayName = '';
        await pumpWithPlayGames(tester, backend: guestBackend);
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(PlayerNameSetupDialog), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'TurboSparrow');
        await tester.tap(find.text('SAVE NAME'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(PlayerNameSetupDialog), findsNothing);
        expect(
          Get.find<LeaderboardController>().profile.value.displayName,
          equals('TurboSparrow'),
        );
        expect(
          Get.find<LeaderboardController>().needsOneTimeNamePrompt.value,
          isFalse,
        );
      },
    );

    testWidgets(
      'renders Global Leaderboard columns, Top 3 styling, YOU badge, filters, outside Top 100 sticky card, offline & retry',
      (tester) async {
        final backend = _FakePlayGamesBackend()
          ..authenticated = true
          ..currentPlayerId = 'me_top5'
          ..currentDisplayName = 'SkyAce'
          ..rawEntries = [
            LeaderboardEntry(
              playerId: 'p1',
              displayName: 'Player A',
              rank: 1,
              displayRank: '#1',
              score: 25600,
              formattedScore: '25,600',
              avatarBytes: _sampleAvatarPng,
            ),
            const LeaderboardEntry(
              playerId: 'p2',
              displayName: 'Player B',
              rank: 2,
              displayRank: '#2',
              score: 22400,
              formattedScore: '22,400',
            ),
            const LeaderboardEntry(
              playerId: 'p3',
              displayName: 'Player C',
              rank: 3,
              displayRank: '#3',
              score: 19800,
              formattedScore: '19,800',
            ),
            const LeaderboardEntry(
              playerId: 'me_top5',
              displayName: 'SkyAce',
              rank: 4,
              displayRank: '#4',
              score: 17500,
              formattedScore: '17,500',
            ),
          ];

        await pumpWithPlayGames(tester, backend: backend);
        await tester.tap(find.text('GLOBAL LEADERBOARD'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(LeaderboardScreen), findsOneWidget);
        expect(find.text('GLOBAL LEADERBOARD'), findsOneWidget);
        expect(find.text('RANK'), findsOneWidget);
        expect(find.text('PLAYER'), findsOneWidget);
        expect(find.text('PLAYER SCORE'), findsOneWidget);
        expect(find.text('MY POSITION'), findsOneWidget);

        expect(find.text('Player A'), findsOneWidget);
        expect(find.text('25,600'), findsOneWidget);
        expect(find.text('YOU'), findsOneWidget);
        expect(find.text('YOUR RANK #4'), findsOneWidget);
        expect(find.text('17,500'), findsNWidgets(2)); // Row + My Position card

        // Filter tabs Daily / Weekly / All Time trigger GPGS query cleanly
        await tester.tap(find.text('DAILY'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(backend.lastRequestedSpan, equals(LeaderboardTimeSpan.daily));

        await tester.tap(find.text('WEEKLY'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(backend.lastRequestedSpan, equals(LeaderboardTimeSpan.weekly));

        // Outside Top 100 scenario: player rank #1,245 shown strictly in sticky MY POSITION card
        backend.currentPlayerId = 'outside_user';
        backend.currentDisplayName = 'OuterFlier';
        backend.rawEntries = [
          const LeaderboardEntry(
            playerId: 'p1',
            displayName: 'ChampionX',
            rank: 1,
            displayRank: '#1',
            score: 25600,
            formattedScore: '25,600',
          ),
        ];
        backend.rawMyEntry = const LeaderboardEntry(
          playerId: 'outside_user',
          displayName: 'OuterFlier',
          rank: 1245,
          displayRank: '#1,245',
          score: 4850,
          formattedScore: '4,850',
          isCurrentPlayer: true,
        );
        await tester.tap(find.text('ALL TIME'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.text('YOUR RANK #1,245'), findsOneWidget);
        expect(find.text('4,850'), findsOneWidget);
        expect(find.text('YOU'), findsNothing); // Not duplicated inside Top list!

        // Unavailable personal rank shows honest "Rank unavailable" (no fake rank)
        backend.rawMyEntry = null;
        await tester.tap(find.byIcon(Icons.refresh_rounded));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('Rank unavailable'), findsOneWidget);

        // Offline shows clear Offline state with Retry (zero fake rows)
        backend.hasNetwork = false;
        await tester.tap(find.byIcon(Icons.refresh_rounded));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('OFFLINE'), findsOneWidget);
        expect(find.text('ChampionX'), findsNothing);
        expect(find.text('RETRY'), findsOneWidget);

        // Retry after network restored recovers clean live list
        backend.hasNetwork = true;
        await tester.tap(find.text('RETRY'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('ChampionX'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'supports compact 320x568 and tablet 800x1280 layouts + GameOver score auto-submission',
      (tester) async {
        final backend = _FakePlayGamesBackend()
          ..rawEntries = const [
            LeaderboardEntry(
              playerId: 'p1',
              displayName: 'LeaderOne',
              rank: 1,
              displayRank: '#1',
              score: 999,
              formattedScore: '999',
            ),
          ];

        // Compact phone viewport (320x568)
        await pumpWithPlayGames(
          tester,
          backend: backend,
          surfaceSize: const Size(320, 568),
        );
        await tester.ensureVisible(find.text('GLOBAL LEADERBOARD'));
        await tester.pump();
        await tester.tap(find.text('GLOBAL LEADERBOARD'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(LeaderboardScreen), findsOneWidget);
        expect(find.text('MY POSITION'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tablet viewport (800x1280) layout check
        tester.view.physicalSize = const Size(800, 1280);
        await tester.pump();
        expect(find.byType(LeaderboardScreen), findsOneWidget);
        expect(find.text('LeaderOne'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Trigger GameController completion -> automatically submits valid final score
        final gameCtrl = Get.find<GameController>();
        gameCtrl.prepareNewRun();
        gameCtrl.startPlaying();
        for (var i = 0; i < 12; i++) {
          gameCtrl.incrementScore();
        }
        await gameCtrl.triggerGameOver();
        await tester.pump(const Duration(milliseconds: 300));
        expect(backend.submittedScores, contains(12));
      },
    );
  });
}
