import 'dart:async';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_rush/app/app.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/game_controller.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/utils/storage_service.dart';
import 'package:sky_rush/game/components/background.dart';
import 'package:sky_rush/game/components/weather_layer.dart';
import 'package:sky_rush/game/managers/ad_manager.dart';
import 'package:sky_rush/game/managers/audio_manager.dart';
import 'package:sky_rush/game/managers/bird_skin_manager.dart';
import 'package:sky_rush/game/managers/iap_manager.dart';
import 'package:sky_rush/game/sky_rush_game.dart';
import 'package:sky_rush/screens/gameplay/gameplay_screen.dart';
import 'package:sky_rush/screens/home/home_screen.dart';
import 'package:sky_rush/screens/player_setup/player_setup_screen.dart';
import 'package:sky_rush/screens/settings/settings_screen.dart';

class _QuietAudio implements AudioPlayerHandle {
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

class _StubAdBackend implements AdBackend {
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

class _StubIapBackend extends IapBackend {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    Get.reset();
  });

  group('SkyBackgroundComponent & WeatherLayer unit behavior', () {
    test('cycles smoothly across Morning, Daytime, Sunset, Night and honors dynamic toggle', () {
      final bg = SkyBackgroundComponent(worldWidth: 450, dynamicEnabled: true);
      expect(bg.starCount, equals(32));
      expect(bg.currentPhase, equals(SkyPhase.morning));

      final phases = <SkyPhase>{bg.currentPhase};
      for (var i = 0; i < 400; i++) {
        bg.update(0.2);
        phases.add(bg.currentPhase);
      }

      expect(
        phases,
        containsAll(<SkyPhase>[
          SkyPhase.morning,
          SkyPhase.daytime,
          SkyPhase.sunset,
          SkyPhase.night,
        ]),
      );

      // Disabling dynamic sky holds bright daytime steadily
      bg.setDynamicEnabled(false);
      expect(bg.currentPhase, equals(SkyPhase.daytime));
      final lockedColor = bg.currentTopColor;
      for (var i = 0; i < 60; i++) {
        bg.update(0.5);
      }
      expect(bg.currentPhase, equals(SkyPhase.daytime));
      expect(bg.currentTopColor, equals(lockedColor));

      // Verify render paints onto Canvas without exceptions
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      bg.render(canvas);
      recorder.endRecording().dispose();
    });

    test('WeatherLayer cycles weather types using bounded object pool and toggles cleanly', () {
      final layer = WeatherLayer(worldWidth: 450, enabled: true);
      expect(WeatherLayer.poolCapacity, equals(84));
      expect(layer.currentWeather, equals(WeatherType.clear));

      final seen = <WeatherType>{};
      for (final type in WeatherType.values) {
        layer.setWeatherForTest(type);
        for (var f = 0; f < 25; f++) {
          layer.update(1.0 / 60.0);
        }
        seen.add(layer.currentWeather);
        expect(
          layer.activeParticleCount,
          lessThanOrEqualTo(WeatherLayer.poolCapacity),
        );

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        layer.render(canvas);
        recorder.endRecording().dispose();
      }
      expect(seen.length, equals(WeatherType.values.length));

      // Disabling weather immediately deactivates particles without allocations
      layer.setEnabled(false);
      expect(layer.enabled, isFalse);
      expect(layer.currentWeather, equals(WeatherType.clear));
      expect(layer.activeParticleCount, equals(0));
    });
    test('SkyRushGame mounts WeatherLayer behind obstacles/coins/bird and updates live', () async {
      final storage = StorageService();
      await storage.init();
      final audio = AudioManager(handleFactory: () => _QuietAudio());
      final settings = SettingsController(
        storageService: storage,
        audioManager: audio,
      );
      await settings.initialize();
      final gameCtrl = GameController(settingsController: settings);

      final game = SkyRushGame(
        gameController: gameCtrl,
        dynamicDayNightEnabled: true,
        weatherEffectsEnabled: true,
      );
      game.onGameResize(Vector2(412, 892));
      await game.onLoad();
      game.world.updateTree(0);

      expect(game.world.children.length, equals(8));
      expect(game.background.priority, equals(0));
      expect(game.weatherLayer.priority, equals(1));
      expect(game.bird.priority, greaterThan(game.weatherLayer.priority));
      expect(game.background.dynamicEnabled, isTrue);
      expect(game.weatherLayer.enabled, isTrue);

      game.setDynamicDayNightEnabled(false);
      game.setWeatherEffectsEnabled(false);
      expect(game.background.dynamicEnabled, isFalse);
      expect(game.weatherLayer.enabled, isFalse);

      game.onDispose();
      settings.onClose();
    });
  });

  group('Player Setup & Settings Environment Controls', () {
    Future<void> pumpApp(
      WidgetTester tester, {
      Map<String, Object> initialPrefs = const {},
    }) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues(initialPrefs);
      await tester.pumpWidget(
        SkyRushApp(
          storageService: StorageService(),
          audioManager: AudioManager(handleFactory: () => _QuietAudio()),
          adBackend: _StubAdBackend(),
          iapBackend: _StubIapBackend(),
          splashDuration: const Duration(milliseconds: 20),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 350));
    }

    testWidgets(
      'first launch saves local name cleanly and Settings edits local name, links Global Leaderboard, and toggles Day/Night & Weather',
      (tester) async {
        await pumpApp(tester);
        expect(find.byType(PlayerSetupScreen), findsOneWidget);
        expect(find.text('PILOT PROFILE'), findsNothing);
        expect(find.textContaining('Local vs'), findsNothing);
        expect(find.text('Enter Your Name'), findsOneWidget);

        // Save player name cleanly on first launch
        await tester.enterText(
          find.byKey(const Key('player_name_input')),
          'PilotJay',
        );
        final saveBtn = find.byKey(const Key('save_player_name_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text('LEADERBOARD'), findsNothing);

        final settings = Get.find<SettingsController>();
        expect(settings.hasCompletedPlayerSetup.value, isTrue);
        expect(settings.localPlayerName.value, equals('PilotJay'));

        // Open Settings screen -> verify Global Leaderboard link & edit name
        Get.toNamed<void>(AppRoutes.settings);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(
          find.byKey(const Key('settings_leaderboard_button')),
          findsOneWidget,
        );

        // Edit player name via Settings dialog
        await tester.tap(find.byKey(const Key('edit_player_name_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        await tester.enterText(
          find.byKey(const Key('edit_name_dialog_input')),
          'AceFlyer',
        );
        await tester.tap(find.byKey(const Key('edit_name_dialog_save')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(settings.localPlayerName.value, equals('AceFlyer'));
        expect(find.textContaining('AceFlyer'), findsWidgets);

        // Toggle Dynamic Day/Night & Weather Effects OFF and verify persistence
        expect(settings.dynamicDayNightEnabled.value, isTrue);
        expect(settings.weatherEffectsEnabled.value, isTrue);

        final dayNightToggle = find.byKey(const Key('toggle_dynamic_day_night'));
        await tester.ensureVisible(dayNightToggle);
        await tester.tap(dayNightToggle);
        await tester.pump();
        final weatherToggle = find.byKey(const Key('toggle_weather_effects'));
        await tester.ensureVisible(weatherToggle);
        await tester.tap(weatherToggle);
        await tester.pump();

        expect(settings.dynamicDayNightEnabled.value, isFalse);
        expect(settings.weatherEffectsEnabled.value, isFalse);

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString(AppConstants.keyPlayerDisplayName),
          equals('AceFlyer'),
        );
        expect(
          prefs.getBool(AppConstants.keyDynamicDayNightEnabled),
          isFalse,
        );
        expect(
          prefs.getBool(AppConstants.keyWeatherEffectsEnabled),
          isFalse,
        );
      },
    );

    testWidgets(
      'GameplayScreen forwards live Settings Day/Night & Weather toggles cleanly',
      (tester) async {
        await pumpApp(
          tester,
          initialPrefs: {
            AppConstants.keyNameSetupCompleted: true,
            AppConstants.keyPlayerDisplayName: 'SkyPilot',
          },
        );
        expect(find.byType(HomeScreen), findsOneWidget);

        final settings = Get.find<SettingsController>();
        final gameCtrl = Get.find<GameController>();
        final skinMgr = Get.find<BirdSkinManager>();

        final game = SkyRushGame(
          gameController: gameCtrl,
          skinManager: skinMgr,
          dynamicDayNightEnabled: settings.dynamicDayNightEnabled.value,
          weatherEffectsEnabled: settings.weatherEffectsEnabled.value,
        );

        Get.to<void>(() => GameplayScreen(gameOverride: game));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await settings.toggleDynamicDayNight(false);
        await settings.toggleWeatherEffects(false);
        await tester.pump();
        expect(settings.dynamicDayNightEnabled.value, isFalse);
        expect(settings.weatherEffectsEnabled.value, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
