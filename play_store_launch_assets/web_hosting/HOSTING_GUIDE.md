# Hosting Guide — Privacy Policy & `app-ads.txt` (Phase 4 & Phase 5)

This folder (`web_hosting/`) contains static files ready to publish over **HTTPS** so both **Google Play Console** (Privacy Policy URL) and **Google AdMob** (`app-ads.txt` domain crawler) verify cleanly.

---

## CRITICAL AD-TECH RULE FOR `app-ads.txt`

> [!IMPORTANT]
> Per the IAB Tech Lab `app-ads.txt` specification and Google AdMob requirements, Google's crawler looks for `app-ads.txt` **ONLY at the root of your developer website domain** (`https://<your-domain>/app-ads.txt`), **NEVER** inside a subdirectory like `/sky_rush/app-ads.txt`.

Therefore, on **GitHub Pages**, check which site type you publish:
1. **Option A — GitHub User/Org Root Site (Recommended FREE HTTPS + Root `app-ads.txt`):**
   - Repository name: `Tarunpatel56.github.io` (under your GitHub account `Tarunpatel56`)
   - Live domain: `https://tarunpatel56.github.io`
   - Privacy Policy URL: `https://tarunpatel56.github.io/privacy-policy.html` *(works cleanly)*
   - `app-ads.txt` URL: `https://tarunpatel56.github.io/app-ads.txt` *(domain root -> AdMob crawler accepts this!)*
   - Play Console Developer Website field: `https://tarunpatel56.github.io`
2. **Option B — Custom Domain / Cloudflare Pages / Firebase Hosting:**
   - Upload `index.html`, `privacy-policy.html`, and `app-ads.txt` to your custom domain root (e.g., `https://flutrotech.com/` -> `/privacy-policy.html` and `/app-ads.txt`).
3. **Why NOT project-path Pages (`https://tarunpatel56.github.io/sky_rush/`):**
   - Privacy Policy at `/sky_rush/privacy-policy.html` would work in Play Console, **BUT** AdMob strips the path `/sky_rush` and crawls `https://tarunpatel56.github.io/app-ads.txt`! So placing `app-ads.txt` only in a project subpath repo fails AdMob verification unless the `Tarunpatel56.github.io` user repo ALSO serves `/app-ads.txt` at its root.

---

## Steps Before Deploying

1. Edit `privacy-policy.html` and `index.html` inside `web_hosting/` (and `legal/privacy-policy.md`) to replace:
   - `[DEVELOPER_SUPPORT_EMAIL]` with FLUTRO Technologies' active Play Console support email
   - `[PRIVACY_POLICY_URL]` with your chosen live HTTPS URL (e.g., `https://tarunpatel56.github.io/privacy-policy.html`)
2. Confirm `app-ads.txt` contains exact single line:
   ```text
   google.com, pub-9007636609574082, DIRECT, f08c47fec0942fa0
   ```
3. Push `index.html`, `privacy-policy.html`, and `app-ads.txt` to root of `https://github.com/Tarunpatel56/Tarunpatel56.github.io` (GitHub Pages enabled on `main` / root folder) **or** deploy via Firebase Hosting / Cloudflare Pages / custom domain root.
4. **Verify Live URLs before Play Console / AdMob submission:**
   - Open `https://<domain>/privacy-policy.html` -> HTTP `200`, readable without login/paywall.
   - Open `https://<domain>/app-ads.txt` -> HTTP `200`, plain-text (`text/plain`), returns exact `google.com, pub-9007636609574082, DIRECT, f08c47fec0942fa0` line without HTML wrapper.
   - Paste exact `https://<domain>` into Google Play Console **Store Settings -> Website** (that is how AdMob discovers your domain!).
   - Paste exact `https://<domain>/privacy-policy.html` into Google Play Console **App Content -> Privacy Policy**.
   - In Google AdMob -> **Apps -> Sky Rush -> app-ads.txt**, click **Check for updates** after Play Store listing links your Developer Website.
