# Google Play Games Services Setup Guide — Sky Rush

**Package Name:** `com.skyrush.sky_rush`  
**Developer Account:** FLUTRO Technologies  
**Android Bridge:** [PlayGamesBridge.kt](file:///d:/game/android/app/src/main/kotlin/com/skyrush/sky_rush/PlayGamesBridge.kt) (`com.google.android.gms:play-services-games-v2:20.1.2`)  
**Resource Config File:** [games_ids.xml](file:///d:/game/android/app/src/main/res/values/games_ids.xml)

---

## Step 1: Create a Google Play Games Services Project

1. Open [Google Play Console](https://play.google.com/console) and select **Sky Rush (`com.skyrush.sky_rush`)**.
2. In the left navigation bar, go to **Grow -> Play Games Services -> Setup and management -> Configuration**.
3. Choose **No, my game doesn't use Google APIs** *(recommended if starting fresh — Play Console creates the linked Google Cloud OAuth project automatically)* or select your existing Google Cloud Project.
4. Click **Create** to generate your **Play Games Services Project**.
5. Copy the numeric **Project ID** *(for example: `123456789012`)* shown under **Properties** / **Project ID**.

---

## Step 2: Link Android Application & SHA-1 Signing Fingerprints

You must authorize **BOTH** your **Debug SHA-1** *(for local USB debugging)* AND your **Upload / Play App Signing Release SHA-1** *(for Internal Testing & Production)*:

1. Obtain your local certificates' SHA-1 fingerprints:
   - **Debug SHA-1:**
     ```powershell
     keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
     ```
   - **Release Upload Keystore SHA-1** *(alias `skyrush`, path from `android/key.properties`)*:
     ```powershell
     keytool -list -v -keystore "<PATH_FROM_key.properties>" -alias skyrush
     ```
   - **Google Play App Signing Key Certificate SHA-1:** Copy directly from **Google Play Console -> Test and release -> Setup -> App signing -> App signing key certificate -> SHA-1**! *(Crucial for users downloading from Play Store Internal Testing / Production!)*
2. Inside **Play Console -> Play Games Services -> Setup and management -> Configuration**:
   - Under **Credentials**, click **Add credential**.
   - Select **Android**, confirm package name **`com.skyrush.sky_rush`**, select/create the OAuth 2.0 client ID for your **Release / Play App Signing SHA-1**, and repeat to add a credential for your **Debug SHA-1**.
   - Save changes cleanly.

---

## Step 3: Create the Global Leaderboard in Play Console

1. Go to **Grow -> Play Games Services -> Setup and management -> Leaderboards**.
2. Click **Create leaderboard**.
3. Configure exact Sky Rush leaderboard fields:
   - **Name:** `Sky Rush Global High Scores` *(or `Global High Scores`)*
   - **Score formatting:** `Numeric` (`0` decimal places)
   - **Ordering:** **Larger is better** *(CRITICAL — ensures highest score always ranks `#1` and GPGS never overwrites higher scores with lower scores)*
   - **Limits (Min / Max):** Optional *(leave blank or Min `0`)*
4. Click **Save**.
5. Copy the generated **Leaderboard ID** *(looks like `CgkI...`)*.

> **Single Leaderboard vs Separate Time Spans:**  
> A **single Google Play Games Leaderboard ID** natively maintains **Daily**, **Weekly**, and **All-Time** rankings simultaneously (`TIME_SPAN_DAILY`, `TIME_SPAN_WEEKLY`, `TIME_SPAN_ALL_TIME`). You only need one ID (`leaderboard_global_all_time_id`), while [games_ids.xml](file:///d:/game/android/app/src/main/res/values/games_ids.xml) also allows optional separate `leaderboard_global_weekly_id` and `leaderboard_global_daily_id` values if desired.

---

## Step 4: Configure Resource IDs in the Android Project

Edit [games_ids.xml](file:///d:/game/android/app/src/main/res/values/games_ids.xml):

```xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="play_games_app_id" translatable="false">YOUR_NUMERIC_PROJECT_ID</string>
    <string name="leaderboard_global_all_time_id" translatable="false">YOUR_LEADERBOARD_ID</string>
    <string name="leaderboard_global_weekly_id" translatable="false"></string>
    <string name="leaderboard_global_daily_id" translatable="false"></string>
</resources>
```

Note: [AndroidManifest.xml](file:///d:/game/android/app/src/main/AndroidManifest.xml) already binds `com.google.android.gms.games.APP_ID` to `@string/play_games_app_id` and safely skips initialization when placeholders are unconfigured so unconfigured local builds never crash.

---

## Step 5: Configure Authorized Testers & Publish Play Games Services

1. Go to **Grow -> Play Games Services -> Setup and management -> Testers**.
2. Add your test Google accounts *(including all Internal Testing Gmail accounts)* under the **Testers** tab, and enable **Release tracks** (Internal testing / Closed testing) under **Release tracks** tab.
3. Go to **Grow -> Play Games Services -> Setup and management -> Publishing**:
   - Review all checklist items (`Game details`, `Configuration & OAuth SHA-1`, `Leaderboard`).
   - Click **Publish** to activate Play Games Services *(before publishing Play Games Services, only added test accounts can test; after publishing your Play Games configuration AND publishing your app, all Google Play users can use the leaderboard)*.

---

## Step 6: Verification Checklist on Real Android Device

Before releasing publicly, install the configured build via Google Play Internal Testing (or signed APK matching linked SHA-1) on a physical Android phone with Google Play Games app installed and verify:
- Automatic sign-in prompt & profile name + avatar retrieval (zero unnecessary name input prompt).
- Playing and scoring -> auto-submission upon Game Over -> refreshing `GLOBAL LEADERBOARD`.
- Switching Daily / Weekly / All Time filters cleanly.
- Account switching between two authorized Play Games tester accounts updates player identity, `"YOU"` row, and `MY POSITION`.
- Turning off Wi-Fi/Mobile Data during Game Over queues pending high score cleanly without overwriting higher scores and syncs once back online.
