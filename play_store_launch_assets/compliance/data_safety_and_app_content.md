# Google Play Console Data Safety & App Content Audit — Sky Rush

**App Name:** Sky Rush  
**Package ID:** `com.skyrush.sky_rush`  
**Developer:** FLUTRO Technologies  
**Audited Version:** `1.0.1` (`versionCode: 2`)  
**Scope:** Read-only code & dependency inspection (`pubspec.lock`, merged release `AndroidManifest.xml`, `ad_service.dart`, `purchase_service.dart`, `storage_service.dart`, `analytics_manager.dart`, `settings_screen.dart`). Zero Firebase, Crashlytics, Sentry, user login, or backend analytics servers exist in this build.

---

## 1. Third-Party SDKs & Data Flows Verified in Build

| SDK / Component | Package / Version (`pubspec.lock`) | Behavior Observed in Code / Merged Manifest |
|---|---|---|
| Google Mobile Ads | `google_mobile_ads: 9.2.0` | Loads Banner, Interstitial, and Rewarded ads using AdMob App ID `ca-app-pub-9007636609574082~6324362938`. Declares `AD_ID`, `ACCESS_ADSERVICES_AD_ID`, `ACCESS_ADSERVICES_ATTRIBUTION`, `ACCESS_ADSERVICES_TOPICS`, `INTERNET`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`, `FOREGROUND_SERVICE`. Collects Advertising ID, IP-based coarse location, device/ad interactions, and SDK diagnostics per Google Mobile Ads Data Safety disclosure. |
| Google Play Billing | `in_app_purchase: 3.3.1` (`in_app_purchase_android: 0.5.5`) | Handles optional coin packs & `remove_ads` upgrade via `com.android.vending.BILLING`. Financial payment card details stay inside Google Play (never accessed or stored by Sky Rush). Only product IDs / Play purchase confirmations are processed for entitlement fulfillment. |
| Local Storage | `shared_preferences: 2.5.6` | Stores best score, local coin ledger buckets, skin unlocks, missions, 7-day rewards, sound/music/vibration flags, and local aggregate session metrics **strictly on-device** (`sky_rush_*` keys). **Not uploaded off device.** |
| Analytics (`AnalyticsManager`) | Internal class using `SharedPreferences` | Writes only local aggregate counts (`sky_rush_analytics_v1`) unless an optional custom `AnalyticsBackend` is injected (none injected in `main.dart`). Zero external analytics transmission in release APK/AAB. |
| Http (`http: 1.6.0`) | Transitive dependency in `pubspec.lock` | No direct custom FLUTRO REST API calls exist in `lib/`. |

---

## 2. Google Play Data Safety Form — Exact Answers

> [!IMPORTANT]
> Even though FLUTRO Technologies collects **zero user accounts or backend personal data directly**, Google Play requires developers to declare **all data collected or shared by integrated SDKs (including Google AdMob and Google Play Billing)**. Answer **Yes** to collection & transfer in transit where Google Mobile Ads SDK / Play Billing operate.

### Overview Questions
1. **Does your app collect or share any of the required user data types?**  
   - Answer: **Yes** *(due to third-party Google Mobile Ads SDK & Play Billing purchase events)*.
2. **Is all of the user data collected by your app encrypted in transit?**  
   - Answer: **Yes** *(Google Mobile Ads and Google Play Billing communicate over HTTPS/TLS)*.
3. **Do you provide a way for users to request that their data be deleted?**  
   - Answer: **Select the accurate option for your app/account:**  
     - Because Sky Rush has **no account creation / login**, there is **no in-app account deletion mechanism** required under Play's Account Deletion policy (`Outside the scope of app-account deletion`). You may indicate that users can clear local storage / reset Ad ID on their device and contact `[DEVELOPER_SUPPORT_EMAIL]` for inquiries, OR follow Play Console's optional non-account data deletion URL instructions if exposing a form. *(Do NOT claim an in-app "Delete Account" button exists, because it does not.)*

### Data Types to Declare in Play Console Data Safety

Check **ONLY** the categories triggered by `google_mobile_ads` (AdMob) and `in_app_purchase` (Play Billing), matching Google's official AdMob Data Safety guidance:

| Play Data Safety Category | Data Type | Collected | Shared | Ephemeral? | Required or Optional | Purpose |
|---|---|---|---|---|---|---|
| **Location** | **Approximate location** *(IP-derived by AdMob SDK)* | Yes | Yes | No | Required by AdMob SDK | Advertising or marketing, Analytics, Fraud prevention & compliance |
| **Financial info** | **Purchase history** *(Google Play Billing product orders — NOT credit card numbers)* | Yes | No *(processed via Google Play / app fulfillment)* | No | Optional *(only if user initiates IAP)* | App functionality *(coin pack & `remove_ads` entitlement)*, Fraud prevention |
| **App activity** | **App interactions** *(ad clicks/views, reward completion, SDK events)* | Yes | Yes | No | Automatically collected by AdMob | Advertising or marketing, Analytics, Fraud prevention & compliance |
| **App info and performance** | **Crash logs** & **Diagnostics** *(AdMob / Play Services SDK telemetry)* | Yes | Yes | No | Automatically collected by Google SDKs | Analytics, Advertising or marketing, App functionality |
| **Device or other IDs** | **Device or other IDs** *(Android Advertising ID / AdServices / App Set ID)* | Yes | Yes | No | Automatically collected by AdMob | Advertising or marketing, Analytics, Fraud prevention & compliance |

> **All other Data Safety categories — Personal info (Name, Email, Address, Phone), Precise location, Messages, Photos/Videos, Audio files, Files/Docs, Calendar, Contacts, Health/Fitness, Web browsing:** Mark **NOT collected / NOT shared**.

*(Developer Verification Note: Review the official Google Mobile Ads Android SDK Data Safety table inside Play Console before final sign-off in case your specific AdMob mediation or regional GDPR/UMP settings alter optional flags.)*

---

## 3. Google Play App Content Declarations

| Section | Recommended Answer | Verification Rationale |
|---|---|---|
| **Privacy Policy** | Live HTTPS URL (`Privacy Policy` HTML hosted cleanly) | Required for apps using AdMob / Play Billing & general Play Store compliance. Must match `privacy-policy.html` / `privacy-policy.md`. |
| **App Access** | **All functionality in my app is available without any access restrictions** | Sky Rush has no login wall, no paywalled core mode, and works immediately on first launch. |
| **Ads Declaration** | **Yes, my app contains ads** | Sky Rush uses Google AdMob Banner, Interstitial, and Rewarded video ads (`AD_ID` declared in manifest). Must match Play Store listing's `"Contains ads"` badge. |
| **In-App Purchases** | Active (`coins_500`, `coins_1200`, `coins_3000`, `coins_7000`, `coins_15000`, `remove_ads`) | Automatically linked via `BILLING` permission and active Play Billing products. |
| **Advertising ID Declaration** | **Yes — Advertising ID is used for Advertising or marketing & Analytics** | Matches `com.google.android.gms.permission.AD_ID` merged in `app-release.aab` (`targetSdkVersion 36`). |
| **Content Rating (IARC)** | Complete questionnaire honestly: Cartoon arcade obstacle avoidance, **zero** violence/blood/gambling/user chat/alcohol/drugs/real-money gambling -> Expected **Everyone / PEGI 3 / USK 0** *(exact rating issued by IARC upon submission)*. | Answer **Yes** to "Does the app share user info with third parties?" / "Digital purchases" / "Ads" as prompted cleanly. Virtual coin packs cannot be cashed out or traded (`Simulated gambling` = **No**). |
| **Target Audience & Families Policy** | **Developer Confirmation Required — Suggested: `13–15`, `16–17`, `18 and over` (General Audience, NOT targeting under-13 children)** | **CRITICAL:** Setting Target Age under 13 triggers strict **Google Play Families / Designed for Families** rules (Families-certified AdMob tag `tagForChildDirectedTreatment`, neutral age screen / mixed-audience disclosure, `AD_ID` restrictions for child profiles). `sky_rush` (`pubspec`/`ad_service.dart`) does **not** invoke child-directed UMP/Families ad-tagging or mixed-audience age gating; therefore do **NOT** target `< 13` unless you specifically want a Families review (or update ad SDK configuration). Choose **13 and above / 18 and over** unless FLUTRO Technologies intends a Families compliance update in a future build. Also ensure marketing graphics/descriptions remain honest & age-accurate. |
| **Government Apps / Financial Features / Health / News** | **No** *(Entertainment / Arcade Game only)* | Not applicable. |
| **Data & Foreground Service Permissions** | `FOREGROUND_SERVICE` present only via Google Mobile Ads / Play Services manifest merge | Declare as standard AdMob SDK requirement if Play Console prompts on target API 34+/36 console checks, **only if** Play Console shows a declaration form for this track. |
