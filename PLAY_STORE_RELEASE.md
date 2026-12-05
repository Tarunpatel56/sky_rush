# Sky Rush — Google Play Store Release, AdMob & Billing Setup Guide

## 1. Switching From Test AdMob IDs to Production IDs

During development, Sky Rush safely defaults to Google's official Android Test AdMob IDs (`AdConfig.useProductionIds = false`) while keeping all production IDs configured in:
- **`android/app/build.gradle.kts`** (`productionAdmobAppId = "ca-app-pub-9007636609574082~6324362938"`)
- **`lib/services/ad_service.dart`** (`AdConfig.productionBannerUnitId`, `productionInterstitialUnitId`, `productionRewardedUnitId`)

For controlled production testing and Google Play Store release builds:
```powershell
flutter build apk --release -PADMOB_PROD=true --dart-define=ADMOB_PRODUCTION=true
flutter build appbundle --release -PADMOB_PROD=true --dart-define=ADMOB_PRODUCTION=true
```
Publish your **`app-ads.txt`** file at `https://<your-developer-domain>/app-ads.txt` using `app-ads.txt.template` (`pub-9007636609574082`) and link that website in your Google Play Store listing.

---

## 2. Google Play Console In-App Products Setup

Create these exact **In-app products** (under **Monetize → Products → In-app products**) matching `lib/data/models/coin_package_data.dart`:

| Product ID | Type | Reward | Suggested Price (INR) |
|---|---|---|---:|
| `coins_500` | Consumable (Managed product, auto-consumed) | 500 Coins | ₹29 |
| `coins_1200` | Consumable | 1,200 Coins | ₹59 |
| `coins_3000` | Consumable | 3,000 Coins | ₹129 |
| `coins_7000` | Consumable | 7,000 Coins | ₹249 |
| `coins_15000` | Consumable | 15,000 Coins | ₹499 |
| `remove_ads` | Non-consumable (one-time entitlement) | Remove Banners & Interstitials | ₹99 |

- **Server Verification Hook:** `PurchaseVerifier` in `lib/services/transaction_manager.dart` is separated cleanly so you can wire Google Play Developer API receipt validation on your backend without changing shop UI code.
- **License Testing:** Add your Google tester emails in **Play Console → Setup → License testing** and upload an AAB to **Internal testing** to test real billing flows safely without real charges.

---

## 3. Optional Firebase Analytics Setup

`AnalyticsManager` (`lib/services/analytics_manager.dart`) already tracks all 10 core events (`game_session_start`, `game_start`, `game_over`, `coin_collection`, `bird_selection`, `skin_purchase`, `rewarded_ad_completed`, `interstitial_impression`, `coin_pack_purchase`, `daily_reward_claim`).
To forward events to Firebase Analytics later:
1. Create a Firebase Android app for `com.skyrush.sky_rush`.
2. Download `google-services.json` into `android/app/google-services.json`.
3. Add `firebase_core` + `firebase_analytics` and implement `AnalyticsBackend` calling `FirebaseAnalytics.instance.logEvent(...)`.

---

## 4. Release Keystore & Signed AAB Build

1. Generate upload keystore outside Git:
   ```powershell
   keytool -genkey -v -keystore C:\Users\<you>\upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias skyrush
   ```
2. Create `android/key.properties` (excluded from Git):
   ```properties
   storePassword=YOUR_STORE_PASSWORD
   keyPassword=YOUR_KEY_PASSWORD
   keyAlias=skyrush
   storeFile=C:\\Users\\<you>\\upload-keystore.jks
   ```
3. Build verified release bundle (Flutter automatically compiles ARM64 `arm64-v8a` & `armeabi-v7a` native code):
   ```powershell
   flutter clean
   flutter pub get
   dart analyze
   flutter test
   flutter build appbundle --release
   ```
   Output: `build/app/outputs/bundle/release/app-release.aab`

---

## 5. Google Play Console Store Listing & Declarations

- **App Name:** `Sky Rush`
- **Short Description (≤80 chars):** `Soar through sky gaps, collect gold coins & unlock 20 awesome flying birds!`
- **Full Description:**
  `Take flight in Sky Rush — a fast, colorful 2D arcade sky adventure! Tap to soar past vibrant obstacles, collect spinning gold coins, complete daily missions & achievements, and unlock 20 unique birds including Classic, Golden, Neon, Galaxy, Dragon, Lightning, Diamond, Ninja, Lava & Legendary Phoenix! Beat your high score, earn Bronze-to-Platinum medals, and claim daily login rewards.`
- **Graphics Needed:** 512×512 PNG icon (`assets/images/app_icon.png` / launcher icon), 1024×500 feature graphic, and 2–8 phone screenshots (`1080×1920` or `1080×2400`).
- **Ads Declaration:** Select **Yes, my app contains ads** (Google AdMob Banner, Interstitial, Rewarded) and link your `app-ads.txt`.
- **Data Safety:** Declare Google Mobile Ads & Google Play Billing SDK collection of Advertising ID / Device IDs / Purchase history (ephemeral or app-functionality & advertising; no account login or personal contact data collected by Sky Rush).
- **Content Rating:** Complete IARC questionnaire (Mild/No violence cartoon arcade, In-app purchases & Ads present).
