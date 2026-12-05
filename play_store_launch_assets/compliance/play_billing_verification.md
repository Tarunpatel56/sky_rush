# Google Play Billing Verification Checklist — Sky Rush

**App Package:** `com.skyrush.sky_rush`  
**Build Version:** `1.0.1` (`versionCode: 2`)  
**Billing Package (`pubspec.lock`):** `in_app_purchase: 3.3.1` / `in_app_purchase_android: 0.5.5` (`com.android.vending.BILLING` present in merged manifest)

---

## 1. Exact Product Catalog Verified in `lib/data/models/coin_package_data.dart`

Your production AAB expects these **exact 6 Play Console Managed In-App Product IDs** (case-sensitive):

| Product ID (`id`) | Product Type | Play Console Setup Type | Reference Display Price (`fallbackPrice`) | In-App Grant / Entitlement |
|---|---|---|---|---|
| `coins_500` | Consumable | One-time product | `₹29` | `+500` coins to player ledger (`CoinSourceBucket.paid`) |
| `coins_1200` | Consumable | One-time product | `₹59` | `+1,200` coins |
| `coins_3000` | Consumable | One-time product | `₹129` | `+3,000` coins |
| `coins_7000` | Consumable | One-time product | `₹249` | `+7,000` coins |
| `coins_15000` | Consumable | One-time product | `₹499` | `+15,000` coins |
| `remove_ads` | Non-consumable | One-time product | `₹99` | Disables Banner & Interstitial ads permanently (Rewarded Ads stay optional) |

> **IMPORTANT Play Console Reminder:** Look at the Play Console distinction between **Consumable** vs **Non-consumable**:
> - In `purchase_service.dart`, `coins_*` products are purchased via `buyConsumable(..., autoConsume: true)` so players can buy them repeatedly.
> - `remove_ads` is purchased via `buyNonConsumable(...)` and is restored automatically at startup + manually via **Restore Purchases** in Coin Shop (`restorePurchases()`).
> - Never configure `remove_ads` as a Subscription — it must be a **One-time (Managed) product**.

---

## 2. Verified Billing Logic in Application Code

Confirmed read-only across `purchase_controller.dart`, `purchase_service.dart`, `transaction_manager.dart`:
- Queries live prices & availability from Google Play Billing (`ShopCatalog.allProductIds` -> 6 IDs) rather than hardcoding static prices (`fallbackPrice` only displays if offline/not loaded, while purchases remain disabled cleanly until Play Billing returns `ProductDetails`).
- Separates purchase states cleanly (`loading`, `available`, `purchasing`, `pending` for slow/cash Play payments, `purchased`, `unavailable`, `error`).
- Deduplicates Play `purchaseId` in `TransactionManager` so duplicate stream notifications never double-credit coins.
- Calls `completePurchase(...)` after verification & ledger persistence so Google Play does not auto-refund unacknowledged purchases after 3 days!
- Restores `remove_ads` via `restorePurchases()` cleanly without granting duplicate coins.

---

## 3. Manual Google Play Console Pre-Launch Billing Checklist

*(Cannot be verified from local codebase alone — must be confirmed directly inside Google Play Console before promoting to Production):*

- [ ] **Merchant / Payments Profile:** Google Play Console developer Payments Profile / Bank account active for paid in-app products (required for Monetize with Play).
- [ ] **All 6 Product IDs Created & Activated:** Open **Monetize with Play -> Products -> In-app products** for `com.skyrush.sky_rush`:
  - Confirm `coins_500`, `coins_1200`, `coins_3000`, `coins_7000`, `coins_15000`, and `remove_ads` are all **Active** (NOT Draft/Inactive!).
- [ ] **Regional Pricing & Taxes Set:** Base prices & multi-currency conversions configured for all distributed countries.
- [ ] **License Testing Verification Completed on Real Device:**
  - Add tester Google account in Play Console **Setup -> License testing**.
  - Install **Internal Testing** build via Play Store link on Android device.
  - Test buying a coin pack (`coins_500`) -> confirm Google Play test card sheet opens (`Free test card, always approves`), coins credit immediately (`+500`), and buying `coins_500` a **second time** succeeds (confirms consumption/acknowledgment works!).
  - Test **Pending transaction / Slow test card** (`Test card, always declines` or delayed test flow) -> confirm no coins are awarded on failure/cancellation.
  - Test buying `remove_ads` -> confirm Banner & Interstitial ads disappear immediately, badge shows Owned, then **reinstall** app & verify **Restore Purchases** / startup restore preserves `Remove Ads`!
- [ ] **Optional Future Enhancement Note (Post-v1.0.1):** Codebase currently validates purchase payloads locally via `StructuralPurchaseVerifier` (client-side structural verification, no custom FLUTRO backend). This works cleanly for offline-friendly casual arcade games without modifying frozen code; if Sky Rush scales significantly later, server-side Google Play Developer API receipt validation can be plugged into `PurchaseVerifier` in a future version.
