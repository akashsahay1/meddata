# Medikabiz — Google Play release

Updated 13 Nov 2026. Nothing has been uploaded yet. The app goes into the **owner's** Play Console.

Decided 13 Nov 2026 (owner): the Android app ships on Google Play as `com.medikabiz.app`; plans are bought with **Google Play Billing** (Razorpay and coupons removed); the website and legal pages name Medikabiz as the provider.

## Stack

- `app/`: Flutter 3.47.6 (Dart 3.12). Android project in `app/android` (Kotlin DSL), Play Billing Library 9.1 through `in_app_purchase`.
- `backend/`: Laravel 13 + Filament 5 at `https://www.medikabiz.com`. The app calls `/api/v1` there.

## Readiness checklist

| # | Item | Status | Detail |
|---|---|---|---|
| 1 | Release AAB | PASS | `flutter build appbundle --release` → `app/build/app/outputs/bundle/release/app-release.aab` (84.4 MB, signed CN=Medikabiz, cert SHA-256 `35:D0:C6:…:0A:7F`; merged manifest checked 13 Nov 2026), minified and shrunk |
| 2 | Release signing | PASS | `android/key.properties` + `android/app/medikabiz-release.jks` (alias `medikabiz`, RSA 2048, valid to 2054). Both git-ignored: **keep an offline backup**. This is the Play **upload key** |
| 3 | applicationId | PASS | `com.medikabiz.app` (pinned by `app/test/android_release_config_test.dart`). It can never change after the first upload |
| 4 | App name / icon | PASS | Label `Medikabiz`, adaptive "M" icon |
| 5 | versionCode / versionName | PASS | From `pubspec.yaml` `version: 1.0.1+2`. Raise `+N` for every upload |
| 6 | targetSdk | PASS | 36, minSdk 24, compileSdk 36 |
| 7 | API base URL | PASS | Defaults to `https://www.medikabiz.com/api/v1`; don't pass `--dart-define=API_BASE_URL` for the store build |
| 8 | Cleartext HTTP | PASS | Off in release (`usesCleartextTraffic="false"`); only the debug build allows http for a local server |
| 9 | Exact-alarm permissions | PASS | `USE_EXACT_ALARM` / `SCHEDULE_EXACT_ALARM` removed with `tools:node="remove"`; reminders are inexact |
| 10 | Other permissions | PASS | CAMERA (optional), POST_NOTIFICATIONS, RECEIVE_BOOT_COMPLETED, VIBRATE, INTERNET, ACCESS_NETWORK_STATE, and `com.android.vending.BILLING` (added by the billing library). No declaration forms needed |
| 11 | Payments policy | PASS | Google Play Billing in the Android app; the server checks every purchase with Google and acknowledges it. Windows/Mac sell nothing |
| 12 | Account deletion | PASS | In the app: Profile → Delete account. On the web: `https://www.medikabiz.com/delete-account` |
| 13 | Privacy policy | PASS | `https://www.medikabiz.com/privacy-policy` (Google Play payments, Groq for scans, deletion) |
| 14 | Backend production-ready | OPEN | `docs/MEDIKABIZ.md` §10: `APP_ENV=production`, Play service account + RTDN, queue worker, upload limits, `composer audit` updates. Play reviewers use the live server |
| 15 | Reviewer login | OPEN | Play "App access" needs a working test account (email + password) with a plan: give it one in the admin panel (Entitlements, source `manual`) |

## Build

```bash
cd app
flutter clean && flutter pub get
flutter build appbundle --release
# app/build/app/outputs/bundle/release/app-release.aab
```

`key.properties` must exist, or `build.gradle.kts` signs with the **debug** key and Play refuses the upload. Check the signer (Owner must be `CN=Medikabiz`):

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

## Google Play Billing setup (once)

1. **Products** (Play Console → Monetize with Play → Products). Ids must match the admin panel's plans:
   - Subscriptions `premium_monthly` and `premium_yearly`, each with **one base plan** (auto-renewing, monthly / yearly), price in INR, active.
   - One-time product `premium_lifetime` (only if the lifetime plan is sold; otherwise switch that plan off in the admin panel).
   The app shows Play's price and hides any plan Play doesn't sell.
2. **Service account** (lets the server check purchases): Google Cloud console → a project → enable "Google Play Android Developer API" → IAM → Service accounts → create one → Keys → add a JSON key. In Play Console → Users and permissions → invite the service account's email with **View financial data** and **Manage orders and subscriptions** for this app. On the server set `GOOGLE_PLAY_CREDENTIALS=/path/outside/webroot/key.json`, `GOOGLE_PLAY_PACKAGE=com.medikabiz.app`. Permissions can take up to a day to start working.
3. **Real-Time Developer Notifications**: Google Cloud → Pub/Sub → create a topic, grant `google-play-developer-notifications@system.gserviceaccount.com` the Publisher role on it, add a **push** subscription to `https://www.medikabiz.com/api/v1/rtdn?token=<GOOGLE_PLAY_RTDN_TOKEN>` (a long random secret, also in `.env`). Play Console → Monetization setup → set the topic and "Send test notification" (the server answers 200).
4. **Licence testers** (Play Console → Settings → License testing): add the testers' Google accounts so they can buy without being charged.

## Play Console: first release

1. **Access.** The owner invites you (Users and permissions) with Admin, or at least: create/edit draft apps, release to testing tracks and production, manage store presence, manage policy declarations, view app information, view financial data. A new *personal* developer account must run a closed test with 12+ testers for 14 days before production; an *organisation* account doesn't.
2. **Create app.** Name "Medikabiz", default language English (India), App, **Free** (the plans are in-app subscriptions).
3. **Play App Signing.** Upload the AAB and let Google create the app signing key (recommended). `medikabiz-release.jks` is the **upload key**. If it is lost, the owner can ask Google for an upload key reset. (Phones with the old sideloaded APK `com.medstock.med_stock` install the Play app as a new app; their data comes back through sync.)
4. **Internal testing first.** Testing → Internal testing → create a release, upload the AAB, add testers. Install from Play and check: sign up, sync with the Windows app, barcode camera, notifications, **buy a plan as a licence tester, restore it, cancel it in Play, and check the plan follows** (RTDN).
5. **App content** (Policy → App content):
   - Privacy policy: `https://www.medikabiz.com/privacy-policy`
   - App access: "All or some functionality is restricted" + the reviewer account and how to use it
   - Ads: No
   - Content rating: IARC questionnaire, category Utility/Productivity/Business (expect "Everyone")
   - Target audience: 18+ (a business tool)
   - Data safety:
     - **Collected:** name, email, phone (account); customer names, phones and GSTIN on bills (user content); photos and files (supplier bill scans); purchase history (plan); device or other IDs (device id).
     - **Shared:** supplier bill scans with Groq (AI reading, outside India). Payments are handled by Google Play (not "shared" by the app).
     - **Security:** encrypted in transit: Yes. Users can request deletion: Yes, URL `https://www.medikabiz.com/delete-account`.
   - Government app: No. Financial features: none. Health: no health features (a pharmacy *stock* tool with no health data about users).
   - Permission declarations: none.
6. **Store listing:** name ≤ 30 chars, short description ≤ 80, full description ≤ 4000; icon 512 × 512 PNG (from `app/assets/images/logo.png`); feature graphic 1024 × 500; 2–8 phone screenshots (1080 × 1920); category Business; email `support@medikabiz.com`; website `https://www.medikabiz.com`.
7. **Countries:** India.
8. **Production:** promote the tested build and send it for review (the first review can take several days). Then switch the website's "Coming soon on Google Play" to the store link.

## What the owner must provide

- Play Console access, and whether it is a personal or organisation account.
- The Google Cloud service account key and the RTDN setup above (or access to do it).
- Final plan prices for Play (the admin panel's prices are only shown on Windows/Mac).
- Store copy, feature graphic and screenshots (or approval for us to make them).
- A reviewer account with a plan on the live server.
