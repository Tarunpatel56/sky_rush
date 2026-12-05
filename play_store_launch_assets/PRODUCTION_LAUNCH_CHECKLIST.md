# Sky Rush — Google Play Production Launch Readiness Checklist

**App Name:** Sky Rush  
**Package Name:** `com.skyrush.sky_rush`  
**Developer Account:** FLUTRO Technologies  
**Release Version:** `1.0.1` (`versionCode: 2`)  
**Repository:** `https://github.com/Tarunpatel56/sky_rush.git`  
**Code Freeze Status:** **ENFORCED** — Zero source, Gradle, asset, or AAB files modified.

---

## 1. Signed Release AAB & Technical Integrity *(Verified Read-Only)*

- [x] **AAB Present & Intact:** `d:\game\build\app\outputs\bundle\release\app-release.aab` (`58,383,802` bytes / `55.7 MB`, untouched)
- [x] **Upload Signing Certificate Verified:** `jarsigner -verify` exited `0` (`jar verified.`); signed with `CN=Sky Rush, OU=Mobile, O=FLUTRO Technologies, C=IN` (`SHA256withRSA`, `2048-bit`); **NOT** Android Debug certificate
- [x] **Play App Signing Check:** Ensure Play App Signing is enrolled in Play Console (**Release -> Setup -> App signing**) matching upload certificate fingerprint
- [x] **Package ID & Version Confirmed inside AAB:** `com.skyrush.sky_rush`, `versionCode = 2`, `versionName = 1.0.1`
- [x] **Android API Compatibility:** `minSdkVersion = 24`, `targetSdkVersion = 36` *(satisfies Google Play 2025/2026 API 35+ production requirements)*
- [x] **Debuggable Flag Disabled:** `android:debuggable="false"`
- [x] **Production AdMob Configured in AAB:**
  - App ID: `ca-app-pub-9007636609574082~6324362938` (`test ID = False`)
  - Banner ID: `ca-app-pub-9007636609574082/6718068420`
  - Interstitial ID: `ca-app-pub-9007636609574082/3217807113`
  - Rewarded ID: `ca-app-pub-9007636609574082/3506627907`
- [x] **Core Gameplay Ad-Free:** Banner & interstitial ads disabled during active gameplay (`GameplayScreen`)

---

## 2. Store Graphics & Screenshots *(Generated in `play_store_launch_assets/`)*

- [x] **App Icon (`512 × 512` PNG, <= 1 MB):** `graphics/app_icon_512x512.png`
- [x] **Feature Graphic (`1024 × 500` PNG, <= 15 MB):** `graphics/feature_graphic_1024x500.png`
- [x] **Portrait Phone Screenshots (`1080 × 2160` PNG, 9:18 aspect):** `screenshots/`
  - `01_home_screen.png`
  - `02_gameplay_obstacles.png`
  - `03_coin_collection.png`
  - `04_bird_shop.png`
  - `05_game_over_score.png`
  - `06_missions_achievements.png`
  - `07_daily_rewards.png`

---

## 3. Store Listing Metadata *(Ready in `store_listing/play_store_listing.md`)*

- [x] App Title, Short Description (`<= 80` chars), Full Description, Promotional Text, Release Notes (`1.0.1`), Category (`Game -> Arcade`) prepared cleanly with zero fabricated features
- [ ] **Developer Email & Public Contact Info:** Replace `[DEVELOPER_SUPPORT_EMAIL]` in Policy & Play Console Store Settings with FLUTRO Technologies' monitored support email *(cannot be inferred from code)*

---

## 4. Privacy Policy, Website & AdMob `app-ads.txt` Hosting

- [x] Privacy Policy authored cleanly in `legal/privacy-policy.html` & `legal/privacy-policy.md`
- [x] `app-ads.txt` generated with `google.com, pub-9007636609574082, DIRECT, f08c47fec0942fa0`
- [x] Static web deployment bundle prepared in `web_hosting/` (`index.html`, `privacy-policy.html`, `app-ads.txt`, `HOSTING_GUIDE.md`)
- [ ] **Deploy HTTPS Hosting (Manual Action Required):** Push `web_hosting/` to domain root (e.g., `https://tarunpatel56.github.io` or FLUTRO custom domain)
  - Verify `https://<domain>/privacy-policy.html` returns HTTP `200` without login
  - Verify `https://<domain>/app-ads.txt` returns HTTP `200` plain text at **domain root**
  - Add `https://<domain>` as **Developer Website** in Play Console **Store Settings**
  - Add `https://<domain>/privacy-policy.html` in Play Console **App Content -> Privacy Policy**
  - Click **Check for updates** inside AdMob -> **Apps -> Sky Rush -> app-ads.txt** *(currently NOT verified online until hosted)*

---

## 5. Google Play App Content, Data Safety & Account Eligibility

- [x] **Data Safety Mapping Prepared:** `compliance/data_safety_and_app_content.md` accurately declares `google_mobile_ads` + Play Billing data handling (`Approximate location`, `Purchase history`, `App interactions`, `Crash logs & Diagnostics`, `Device or other IDs`, all encrypted in transit)
- [ ] **Enter Declarations in Play Console App Content:**
  - App Access: Free access (no login)
  - Ads Declaration: Yes, contains ads
  - Advertising ID: Yes (Advertising/Marketing & Analytics)
  - Content Rating (IARC): Complete questionnaire cleanly (`Everyone / PEGI 3` expected)
  - Target Audience: Confirm general audience (**13+ / 18+**) unless planning explicit Families Policy / child-directed AdMob tagging in a future build
  - Data Safety: Enter & submit all declarations from `compliance/data_safety_and_app_content.md`
- [ ] **Verify Production Access Eligibility (Account Type Check — Manual Play Console Verification Required):**
  - If **FLUTRO Technologies** is registered as an **Organization Developer Account**: eligible for Production release after Internal Testing & Play Console review once App Content, Privacy Policy, Data Safety, and Store Listing are complete.
  - If registered as a **Personal Developer Account** created after **November 13, 2023**: Google Play **strictly requires a Closed Testing track with at least 12 opted-in testers running continuously for 14 days** before unlocking Production Access (**Internal Testing alone does NOT satisfy the Closed Testing rule for post-Nov-2023 Personal accounts**).
  - Verify FLUTRO Technologies' exact account type & eligibility banner directly in **Google Play Console -> Dashboard / Publishing overview** before requesting Production Access!

---

## 6. Google Play Billing Verification *(Checklist in `compliance/play_billing_verification.md`)*

- [ ] **Merchant / Payments Profile Active** in Play Console
- [ ] **All 6 In-App Products Created & Active** (`coins_500`, `coins_1200`, `coins_3000`, `coins_7000`, `coins_15000`, `remove_ads`)
- [ ] **License Tester End-to-End Purchase & Restore Confirmed** on an Android device via Play Store Internal Testing (`remove_ads` persistence & consumable repeat-buy verified)

---

## 7. Final Pre-Submit Sanity Check

- [ ] All Policy Status / Publishing Overview warnings cleared in Play Console (`0` unresolved declarations)
- [ ] **Target Countries & Regions** selected for Production track
- [ ] **Release Candidate Confirmed:** Same tested Internal Testing `versionCode 2` (`1.0.1`) promoted directly to Production (or identical verified AAB; DO NOT re-sign or alter)
- [ ] Developer gives explicit approval before clicking **Send changes for review / Publish to Production**
