# Privacy Policy for Sky Rush

**Effective Date:** December 5, 2026 *(update to actual Google Play launch date if needed)*  
**App Name:** Sky Rush  
**Package Name:** com.skyrush.sky_rush  
**Developer:** FLUTRO Technologies  
**Contact Email:** `[DEVELOPER_SUPPORT_EMAIL — replace with FLUTRO Technologies Play Console email]`  
**Website / Policy URL:** `[PRIVACY_POLICY_URL — replace with live HTTPS URL after hosting]`

---

## 1. Overview

FLUTRO Technologies ("we", "our", or "us") built **Sky Rush** as an ad-supported mobile arcade game with optional in-app purchases. This Privacy Policy explains how information is handled when you install and play Sky Rush on Android.

By downloading or playing Sky Rush, you agree to the practices described in this Privacy Policy.

---

## 2. Information We Collect and How It Is Stored

### A. Information Stored Locally on Your Device Only
Sky Rush does **not** require user registration, accounts, usernames, passwords, emails, or social logins, and FLUTRO Technologies does **not** operate proprietary backend game servers that upload your gameplay profile.

The following game state and settings are stored **locally on your device** (using Android `SharedPreferences`):
- High score, total games played, cumulative score, and cumulative play duration
- Virtual coin balance and categorized economy ledger (gameplay coins, rewarded ad coins, bonus coins, purchased coins, and skin unlocks)
- Unlocked and equipped bird skins (`20` selectable cosmetic skins)
- Mission/achievement progress and 7-day daily reward claim state
- Audio, background music, and haptic vibration toggle preferences
- Local entitlement flag for the **Remove Ads** non-consumable purchase

Uninstalling the app or clearing app storage on your device removes locally stored progress unless restored by your device backup or Google Play purchase restoration (`Remove Ads`).

### B. Information Processed Automatically by Third-Party SDKs
To provide advertising and Google Play In-App Purchases, Sky Rush integrates trusted third-party SDKs from Google:

#### 1. Google AdMob (`com.google.android.gms` / `google_mobile_ads`)
Sky Rush displays **Banner**, **Interstitial**, and optional user-initiated **Rewarded Ads** (unless the user purchases **Remove Ads**; Rewarded Ads remain strictly opt-in).  
Google AdMob may automatically collect or process:
- **Advertising ID** (`com.google.android.gms.permission.AD_ID`) and Privacy Sandbox / AdServices signals (`ACCESS_ADSERVICES_AD_ID`, `ACCESS_ADSERVICES_ATTRIBUTION`, `ACCESS_ADSERVICES_TOPICS`)
- **Device and technical identifiers** (device model, OS version, screen size, language, app version)
- **Network information & approximate location** derived from IP address
- **Ad performance and interaction events** (impressions, clicks, ad completion for rewards, fraud/bot prevention, and crash/diagnostic telemetry)

For details on how Google handles advertising data and ad personalization controls, please review Google's Privacy Policy and Advertising Policies:
- Google Privacy Policy: https://policies.google.com/privacy
- How Google uses information from sites or apps that use its services: https://policies.google.com/technologies/partner-sites

You can reset or delete your Android Advertising ID or limit personalized ads in your Android device settings (`Settings > Google > Ads` or `Settings > Privacy > Ads`).

#### 2. Google Play Billing (`com.android.vending.BILLING` / `in_app_purchase`)
Sky Rush offers optional in-app purchases processed entirely by **Google Play**:
- Consumable virtual coin packs (`500`, `1,200`, `3,000`, `7,000`, `15,000` Coins)
- Non-consumable **Remove Ads** upgrade

FLUTRO Technologies does **not** collect, receive, or store your credit card numbers, banking credentials, billing address, or full payment details. Purchase verification and fulfillment rely on Google Play purchase tokens and product IDs handled through Google Play's secure billing flow:
- Google Play Terms & Privacy: https://policies.google.com/privacy

---

## 3. Permissions Used by Sky Rush

Sky Rush requests only standard Android permissions required for core gameplay, advertising, purchases, and audio/haptics:
- **`INTERNET` & `ACCESS_NETWORK_STATE`:** Load advertisements and verify Google Play Billing purchases/restorations. Core offline arcade gameplay works without internet access.
- **`com.android.vending.BILLING`:** Process optional in-app purchases and restore non-consumable entitlements (`Remove Ads`).
- **`com.google.android.gms.permission.AD_ID` & AdServices permissions:** Support Google AdMob delivery, attribution, and reward verification.
- **`VIBRATE`:** Provide optional tactile haptic feedback during gameplay events (can be disabled anytime in in-game Settings).
- **`WAKE_LOCK` / `FOREGROUND_SERVICE`:** Merged SDK permissions utilized by Google Mobile Ads components during media playback/ad lifecycle.

Sky Rush does **not** request access to your camera, microphone, contacts, precise GPS location, SMS, phone logs, calendar, or external photo gallery.

---

## 4. Data Sharing and Retention

- FLUTRO Technologies does **not** sell your personal information and does **not** collect personal contact details through the app.
- Automatically collected advertising and purchase telemetry is processed by Google LLC (Google AdMob and Google Play) in accordance with Google's privacy policies and retention schedules.
- Local game save data remains on your device until you clear app data or uninstall Sky Rush.

---

## 5. Children's Privacy

Sky Rush is designed for general audiences (`Everyone` arcade gameplay) and is not intentionally directed at children under the age of 13 (or the applicable age of digital consent in your jurisdiction) without parental guidance. We do not knowingly collect personally identifiable information from children. If you believe personal data was inadvertently collected through a third-party service or support inquiry, please contact us using the email below so we can assist promptly.

---

## 6. Security

FLUTRO Technologies uses HTTPS/TLS transport security enforced by Google Play Billing and Google Mobile Ads SDKs for network communications and keeps all gameplay progression on-device without storing payment credentials or user passwords. No method of electronic storage or transmission is 100% immune to risk, so please keep your Android operating system updated.

---

## 7. Your Choices and Rights

- **Ad Controls:** Opt out of ad personalization or reset your Advertising ID in your Android device settings, or purchase **Remove Ads** inside the Coin Shop to disable Banner and Interstitial ads (Rewarded Ads remain optional).
- **Restore Purchases:** Use the **Restore Purchases** action in the Coin Shop (or reinstall with the same Google Play account) to restore non-consumable **Remove Ads** entitlements.
- **Delete Local Data:** Clear Sky Rush storage in Android App Info or uninstall the game to erase local scores, coins, missions, and preferences.
- **Contact / Deletion Requests:** Depending on your region (including GDPR/EEA, UK GDPR, or CCPA/CPRA), you may request information about privacy practices or deletion of any support correspondence by contacting us at `[DEVELOPER_SUPPORT_EMAIL]`.

---

## 8. Changes to This Privacy Policy

We may update this Privacy Policy periodically when adding features or updating compliance disclosures. Changes will be reflected by updating the **Effective Date** at the top of this page and hosting the revised policy at `[PRIVACY_POLICY_URL]`.

---

## 9. Contact Us

If you have questions about this Privacy Policy or Sky Rush's data practices, contact:

- **Developer:** FLUTRO Technologies  
- **Email:** `[DEVELOPER_SUPPORT_EMAIL]`  
- **Application:** Sky Rush (`com.skyrush.sky_rush`)
