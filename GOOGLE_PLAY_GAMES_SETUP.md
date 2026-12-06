# Google Play Games Services v2 Setup Guide — Sky Rush

**Game Name:** `SkyRush`  
**Package Name:** `com.skyrush.sky_rush`  
**Google Play Games Project ID:** `473559285315`  
**Leaderboard Name:** `SkyRush Global`  
**Leaderboard ID:** `Cgklw_zUkuQNEAIQAQ`  
**Flutter Plugin:** `games_services: ^5.4.2` (`com.google.android.gms:play-services-games-v2:21.0.0`)  
**Resource Config File:** [games_ids.xml](file:///d:/game/android/app/src/main/res/values/games_ids.xml)

---

## Configured Files in Project

- [games_ids.xml](file:///d:/game/android/app/src/main/res/values/games_ids.xml): `play_games_app_id = 473559285315`, `leaderboard_global_all_time_id = Cgklw_zUkuQNEAIQAQ`.
- [AndroidManifest.xml](file:///d:/game/android/app/src/main/AndroidManifest.xml): Declares `<meta-data android:name="com.google.android.gms.games.APP_ID" android:value="@string/play_games_app_id" />`.
- [app_constants.dart](file:///d:/game/lib/core/constants/app_constants.dart): Stores `playGamesProjectId` (`473559285315`) and `playGamesGlobalLeaderboardId` (`Cgklw_zUkuQNEAIQAQ`).
- Auth Service: [play_games_auth_service.dart](file:///d:/game/lib/services/play_games_auth_service.dart)
- Leaderboard Service: [leaderboard_service.dart](file:///d:/game/lib/services/leaderboard_service.dart)

---

## Play Console Verification & Signing Setup

1. Open [Google Play Console](https://play.google.com/console) -> **Sky Rush (`com.skyrush.sky_rush`)**.
2. Go to **Grow -> Play Games Services -> Setup and management -> Configuration**:
   - Confirm Project ID is **`473559285315`**.
   - Under **Credentials**, verify **both**:
     - Your **Google Play App Signing Key Certificate SHA-1** *(copy from Test and release -> Setup -> App signing)* for Play Store Internal/Production installs.
     - Your local **Debug SHA-1** / **Upload Keystore SHA-1** for local USB APK testing.
3. Go to **Grow -> Play Games Services -> Setup and management -> Leaderboards**:
   - Confirm **SkyRush Global (`Cgklw_zUkuQNEAIQAQ`)** is **Numeric (`0` decimals)** and **Larger is better**.
4. Go to **Grow -> Play Games Services -> Setup and management -> Testers**:
   - Add all test Google accounts and enable Internal / Closed Testing release tracks.
5. Go to **Grow -> Play Games Services -> Setup and management -> Publishing**:
   - Publish Play Games Services changes when ready for testers / public users.

---

## Real-Device Test Checklist

Install on a physical Android device with the **Google Play Games** app installed:
- Launch cleanly as a **Guest** (no forced sign-in), play, crash, and confirm local `bestScore` saves.
- Tap **LEADERBOARD** on Home or **SIGN IN WITH GOOGLE PLAY GAMES** on Game Over -> confirm Play Games v2 sign-in succeeds and loads your Play Games profile.
- Confirm your best score submits once after Game Over and tapping **LEADERBOARD** opens the official Google Play Games **SkyRush Global** leaderboard UI.
- Verify offline Game Over preserves your local score and queues/submits after reconnecting.
