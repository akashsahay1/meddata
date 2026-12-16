# Medikabiz — Project Document

> Multi-device pharmacy inventory app for phones + Windows  
> Repo: `D:\meddata` (branch `main`)  
> Last updated: 8 Oct 2026 (P0b, P2, P3, P4 done; pack sizes)

---

## 1. What is Medikabiz

An offline-first inventory app for Indian pharmacy / medical-shop owners. Each shop gets one account; all devices (Android phones, Windows PCs) share the same inventory through the server. The owner can add medicines, track stock and expiry by batch, get alerts, and see reports. Free 7-day trial, then Razorpay-based paid subscription.

### Target users

Independent pharmacy and medical-store owners in India (₹ pricing, English; dates day/month/year), often on budget Android hardware, limited/intermittent internet.

### Repository layout

```
meddata/
├── app/          Flutter app (Android, iOS, Windows desktop)
├── backend/      Laravel 13 + Filament 5 admin (REST API, SQLite/MariaDB)
├── docs/         This file
└── README.md
```

---

## 2. Architecture

### Client (Flutter)

```
app/lib/
├── core/           Platform detection, constants, formatters
├── data/
│   ├── db/         SQLite database (database_helper.dart — products, batches, movements, outbox, sync_state)
│   ├── models/     Medicine, StockMovement, SubscriptionPlan
│   └── repositories/  MedicineRepository (CRUD against local DB)
├── domain/         ExpiryAlertPlan, MedicineStatus, ProductStock
├── presentation/
│   ├── screens/    Home, Inventory, ProductDetail, AddEdit, Alerts, Settings, Login/Signup,
│   │               billing/ (NewBill, Bills, BillDetail, ShopSettings), import/ (ImportWizard), InvoiceScan,
│   │               Subscribe (Google Play Billing), LockScreen, Onboarding, SyncIssues, Reports
│   └── widgets/    MedicineListTile, StatusChip, SummaryTile, SyncBadge, UIKit
├── services/       AuthService, SubscriptionService, NotificationService, SettingsService,
│                   ApiClient, BackupService, DeviceId
├── state/          MedicineProvider (reactive state via ChangeNotifier + Provider)
├── sync/           SyncEngine (push/pull), Outbox (local mutation queue)
└── theme/          AppTheme (green #0A302E + orange #FF6B2C, GoogleSansFlex font)
```

- **State management:** Provider / ChangeNotifier
- **Local DB:** sqflite (+ sqflite_common_ffi for Windows desktop)
- **Notifications:** flutter_local_notifications + timezone (scheduled expiry/low-stock alerts)
- **Barcode:** mobile_scanner (phones only; desktop uses USB scanner typing into the field)
- **Payments:** Google Play Billing (`in_app_purchase`, Play Billing Library 9) in the Android app; the Windows/Mac apps use the plan bought on the phone
- **Export / import:** csv + pdf + printing + share_plus; .xlsx read with `archive` + `xml` (pure Dart)
- **Auth:** Custom Bearer token (no Sanctum) → email/password login → api_tokens table (SHA-256 hash)

### Backend (Laravel 13 + Filament 5)

```
backend/
├── app/
│   ├── Http/Controllers/Api/   AuthController, SyncController, ShopController,
│   │                           PaymentController, BrowserCheckoutController,
│   │                           ConfigController, EntitlementController, etc.
│   ├── Models/                 User, Shop, Product, Batch, StockMovement,
│   │                           PriceChange, Entitlement, PurchaseLog, etc.
│   ├── Filament/Resources/     Admin panel: ShopResource, ProductResource,
│   │                           MasterCatalog, Plans, Entitlements, PurchaseLogs
│   └── Services/               GooglePlayVerifier + GoogleServiceAccount (Play Billing), GroqInvoiceReader (AI invoice
│                               reading), PdfText (a PDF's own text), PdfToImages (PDF pages → JPEGs)
├── routes/api.php              All API routes under /api/v1
├── database/migrations/        Schema
└── database/database.sqlite    Dev database
```

### Platform targets

| Platform | Min version | Notes |
|----------|-------------|-------|
| Android  | minSdk 24 (Android 7.0) | arm64-v8a + armeabi-v7a (32-bit). 24 is the effective floor: Flutter's default, and plugins such as flutter_secure_storage need it |
| iOS      | 14.0 | |
| Windows  | 10+ | sqflite FFI, side navigation, browser payment |

### Design system

- **Brand green:** `#0A302E` (darkest), `#0E4D4A` (primary), `#12615C` (mid)
- **Accent orange:** `#FF6B2C` (CTAs, FAB)
- **Status colors:** green `#12A47C`, amber `#EA8C1F`, red `#E5484D`
- **Font:** GoogleSansFlex (variable weight)
- **Dark mode:** dark teal surfaces, same palette
- **Radii:** 12px inputs, 16px buttons, 18px cards

---

## 3. Data model

### App (local SQLite)

| Table | Purpose |
|-------|---------|
| **products** | id, name, name_norm, manufacturer, category, composition, unit, pack_size, hsn, gst_rate_bp, barcode, low_stock_threshold_units, discount_bp, master_id, notes, version, created_at, updated_at, is_deleted |
| **batches** | id, product_id (FK), party_id (supplier, optional), batch_no, expiry_date, mfg_date, mrp_paise, purchase_rate_paise, server_qty_units, version, created_at, updated_at, is_deleted |
| **parties** | id, type, name, version, is_deleted — read-only copy from the server (DB version 2), for the supplier picker offline |
| **inv_movements** | id, batch_id, product_id, delta_units, reason (add/sell/adjust/restock), ref_type, ref_id, occurred_at, synced |
| **price_changes** | id, batch_id, field, old_paise, new_paise, device_id, created_at |
| **outbox** | seq (auto), mutation_id, table_name, op (upsert/delete/movement), row_id, base_version, data (JSON), status (pending/conflict/rejected), result, created_at |
| **sync_state** | key-value (cursor, linked_account = server user id, linked_email) |

Prices are stored in **paise** (integer). Stock = `server_qty_units` + sum of unsynced `inv_movements`.

**Pack size.** Stock and bill quantities are always in the product's `unit`. `products.pack_size` is how many pieces one pack holds (tablets per strip, ml per bottle — e.g. 6, 1, 10, 15; it is never assumed). It only *does* anything when the unit counts pieces (`Tablets`, `Capsules`, `ML`) and is more than 1 (`PackSize.applies`): then the Add/Edit screen takes stock as strips + loose, the bill screen takes quantities as strips + loose, and bills/invoices read "2 strips + 3 tablets" (`app/lib/domain/pack_size.dart`, `App\Support\PackSize`). A medicine counted in `Strips`/`Bottles` keeps its pack size (from the catalog label, the invoice pack text or the import's "10's") but is counted in whole packs. `bill_items.pack_size` and `sale_return_items.pack_size` are copied at bill time, like `unit`.

**Prices are per price pack.** A batch's `mrp_paise` and `purchase_rate_paise` are per `pricePack` pieces = the pack size when it applies, else one unit. So a strip of 15 at ₹35.50 is stored as 3550 for 15 tablets — never a rounded per-tablet price. Every amount is worked out on the whole line and rounded once: `GstMath.line(..., packSize)` does `gross = round(mrp × qty / packSize)` (same on the server), stock valuation, expiry loss and the profit report do `round(qty × price / pricePack)`, and a purchase entry stores the supplier's per-pack rate as `round(rate × pricePack / units_per_pack)` (the same number when the packs agree). Selling 23 tablets of that strip bills ₹54.43; 30 tablets bill exactly ₹71.00.

### Backend (mirrored + admin tables)

Same products/batches/stock_movements/price_changes per shop, plus: users, shops, devices, entitlements, purchase_logs, master_medicines (shared catalog), app_settings, api_tokens, password_reset_codes, invoice_scans (AI invoice uploads: file, status, extracted JSON, token usage), bills + bill_items (one item row per batch sold, all amounts in paise, seller details, unit and pack_size copied at bill time), invoice_series (per shop + FY counter). Shops gain `legal_name` and `default_gst_rate_bp` (500 = 5%), plus optional `email`, `fssai_no` and `pharmacist_name` / `_reg_no` / `_reg_date` / `_qualification` (printed on invoices when filled). Stock movement reasons include `sale`, `sale_cancel`, `sale_edit`, `purchase`, `purchase_free`, `purchase_cancel`, `expiry_writeoff`. Accounting tables: parties, purchases + purchase_items, party_payments, sale_returns + items, purchase_returns + items, document_series (CN/DN counters); bills gain a nullable `party_id`.

---

## 4. Server sync protocol

Every device in a shop shares inventory through the server. The sync engine (60s periodic + 2s debounce after edits):

1. **Push** — Send outbox mutations (batch of 200). Each carries `mutation_id` (dedup), `table`, `op`, `row_id`, `base_version`, `data`. Server responds per-mutation: `ok` (with new version), `conflict` (with server's current row), or `rejected`.
2. **Pull** — Cursor-based: `GET sync/pull?since=<cursor>&limit=500`. Server returns changed products, batches, stock_movements, price_changes and parties (read-only: id, type, name) since cursor.
3. **Conflicts** — On conflict, the server's row is applied locally immediately (so stale prices are never shown). The user's change stays in `issues` for "Use theirs / Keep mine" resolution.
4. **Account linking** — Local data is linked to the server user id (an email change keeps it). First sync checks if server shop already has data. If both local and server have data → prompt user to merge or discard local. Another account's unsynced changes are never dropped without asking.
5. **Stock** — Never overwritten by sync. Local stock = server_qty_units + unsynced local movements. Movements sync separately.

### Price safety flow

1. Phone edits a batch's MRP → sends the `base_version` it last saw
2. Server: version matches → accept, record in `price_changes` audit table
3. Windows sends an edit based on a stale version → server returns `conflict` + current row
4. Windows shows server price immediately, user chooses "Use theirs / Keep mine"
5. (Future, P3) Billing will re-verify price/version at bill time — stale price = bill refused

---

## 5. API surface (`/api/v1`)

### Public (no auth)
| Method | Endpoint | Purpose |
|--------|----------|---------|
| GET | `/config` | App config: trial_days, plans (product ids = Google Play product ids) |
| POST | `/register-device` | Anonymous device registration |
| POST | `/rtdn?token=` | Google Play Real-Time Developer Notifications (Pub/Sub push; the secret is `GOOGLE_PLAY_RTDN_TOKEN`). Re-reads the purchase from Google; renewals, cancels, holds, upgrades (linked token) and refunds update the plan |

### Auth (public, throttled)
| Method | Endpoint | Purpose |
|--------|----------|---------|
| POST | `/auth/register` | Create account (`phone` required: 10-digit Indian mobile, kept as 10 digits; `terms_accepted` must be true when sent; `referral_code` optional, but refused if it is not an active code) |
| POST | `/auth/login` | Login → Bearer token |
| POST | `/auth/forgot-password` | Request reset code |
| POST | `/auth/reset-password` | Reset with code |

### Authenticated (Bearer token)
| Method | Endpoint | Purpose |
|--------|----------|---------|
| POST | `/auth/logout` | Revoke token |
| GET | `/auth/me` | Current user profile |
| PATCH | `/auth/profile` | Update profile |
| POST/DELETE | `/auth/avatar` | Profile photo |
| POST | `/auth/change-password` | Change password |
| DELETE | `/auth/account` | Delete the account and its shop's data, password re-typed (422 wrong password, 403 admin). Also the public web page `/delete-account` (email + password), for Google Play |
| GET/PATCH | `/shops/current` | Current shop details |
| GET | `/sync/status` | Sync cursor + counts |
| GET | `/sync/pull` | Pull changes since cursor |
| POST | `/sync/push` | Push outbox mutations |
| GET | `/entitlement` | Current subscription status |
| POST | `/device/trial` | Register/check trial |
| POST | `/purchase/verify` | Google Play purchase (`product_id`, `purchase_token`): checked with the Play Developer API, must be bought by this account (obfuscated account id), acknowledged. 202 pending, 403 `other_account`, 422 `invalid`/`unknown_product`, 502 `store_unreachable` |
| POST | `/backup` | Upload backup |
| GET | `/backup/latest` | Download latest backup |
| GET | `/bills` | Bills by date range/search/status (`due=1`: money still due), paginated, with range total and balance due |
| POST | `/bills` | Create bill (201; 200 + `replayed` on retry; 409 price changed; 422 stock/batch, `received_exceeds_total`, `party_required`, `discount_exceeds_amount`). A line's discount is `discount_bp` (%) or `discount_paise` (rupees off), not both |
| GET | `/bills/{id}` | Bill with items + GST summary (other shop → 404) |
| PATCH/PUT | `/bills/{id}` | Edit bill in place, same body as create (422 `bill_cancelled`, `has_returns`, `has_payments`, `payments_exceed_total`, stock; 409 price) |
| POST | `/bills/{id}/cancel` | Cancel bill: stock back, number stays used |
| GET/POST | `/parties` | List (type, search, balances) / create (retry-safe uuid; 422 bad/duplicate GSTIN) |
| GET/PATCH/DELETE | `/parties/{id}` | Party with balance and open documents / update / soft delete (422 `balance_not_zero`) |
| GET | `/parties/{id}/ledger` | Running-balance ledger (`from`, `to`) |
| GET/POST | `/payments` | Payments in/out (422 `over_allocated`, `not_payable`) |
| POST | `/payments/{id}/cancel` | Cancel a payment |
| GET/POST | `/purchases` | Supplier bills; server adds the stock (422 `duplicate_invoice`, `party_not_supplier`, `plan_limit`, …) |
| GET | `/purchases/{id}` | Purchase with outstanding and returned qty |
| POST | `/purchases/{id}/cancel` | Takes the stock back out (422 `has_returns`, `has_payments`, `insufficient_stock`) |
| GET/POST | `/sale-returns`, GET `/sale-returns/{id}` | Credit notes (422 `return_exceeds_sold`, `bill_cancelled`) |
| GET/POST | `/purchase-returns`, GET `/purchase-returns/{id}` | Debit notes (422 `return_exceeds_bought`, `insufficient_stock`) |
| GET | `/gst/gstr1`, `/gst/gstr3b` | Monthly GST summaries (`month=Y-m`), for CA review |
| GET | `/reports/profit` | Profit by day/product/category from bills (`from`, `to`) |
| GET | `/auth/devices` | Devices signed in to the account (`current` marks the asking one) |
| DELETE | `/auth/devices/{id}` | Sign one device out (a lost phone) |
| GET | `/prescription-register` | Schedule H/H1/X/NRx lines sold, with patient and doctor (`from`, `to`, optional `schedule`) |
| GET | `/medicines/search` | Search master catalog (`?q=` name prefix or `?barcode=`) |
| POST | `/invoices/scan` | Upload purchase invoice photo/PDF for AI reading (202) |
| GET | `/invoices/scan/{id}` | Scan status + extracted lines |

---

## 6. Subscription & monetization

### Model (Google Play on Android, Razorpay on Windows/Mac — owner's decision, 2 Dec 2026)

- **7-day free trial** from first login. After trial with no paid subscription → full app lock (LockScreen paywall).
- **Plans** are Google Play products: subscriptions `premium_monthly`, `premium_yearly` (one base plan each) and the one-time product `premium_lifetime` (not sold since 4 Dec 2026; kept for past buyers). The admin panel's plans (`/config`) give names, features and order; the app shows **Play's price**, and only plans Play actually sells.
- **Android app:** bought through Google Play Billing. **Renewal / cancel / refunds** happen in Google Play; the server follows them through Real-Time Developer Notifications.
- **Windows and Mac apps:** Razorpay browser checkout with admin-panel coupons (e.g. MEDIKABIZ30, MEDIKABIZ70). One-time payments that don't renew. `order/create` refuses a device that synced as Android or iOS (403 `desktop_only`). (13 Nov 2026 the other system removed Razorpay for Play only; on 2 Dec 2026 the owner brought it back for desktop.)
- A plan belongs to the account, so a plan bought on either side unlocks every device.

### Entitlement logic

App is unlocked if ANY of:
- Within 7-day trial (`trial_ends_at` in future), OR
- Active paid plan: `source` `google_play` (checked with Google), `razorpay` (desktop), `coupon` or `manual` (given in the admin panel); not expired, or lifetime

Otherwise → LockScreen. The app treats an entitlement as paid when `premium` is true and `source` is not `trial` (`SubscriptionService.isPaid`).

### Purchase flow

Google Play (Android):

1. Paywall → Subscribe → Play's payment sheet, with `obfuscatedAccountId` = sha256(`medikabiz:<user id>`) (same in app and server; shared test value).
2. The purchase arrives on the store stream → `POST /purchase/verify` (`product_id`, `purchase_token`).
3. Server reads it from the Play Developer API (subscriptionsv2 / purchases.products) as the service account, checks product, state, expiry and the account id, acknowledges it, stores the entitlement (`expiry_time` in the app's timezone).
4. Only after the server said yes does the app complete the purchase. Offline or server down: it stays unfinished and Play hands it back at the next start (nothing lost).
5. Google sends RTDN to `/rtdn?token=…` on renewals, cancels, holds, upgrades and refunds; the server re-reads the purchase and updates the plan.
6. A paid user sees "Manage in Google Play" (change or cancel there). "Restore purchase" re-sends this Google account's plans.

### Coupon data model (Razorpay only)

`code` (unique), `type` (percentage|flat), `value`, `max_uses`, `used_count`, `min_amount`, `plan_id` (nullable), `valid_from`, `valid_until`, `is_active`.

### Razorpay flow (Windows / Mac)

1. User taps plan → optional coupon → `POST /order/create` (applies coupon)
2. Razorpay checkout opens in the browser
3. On success → `POST /payment/verify` (signature check) → entitlement activated
4. App caches entitlement locally (works offline)
5. The browser opens `/pay/{order}`, server verifies and activates, app auto-refreshes
6. Buying while a plan is still running (renew early, Monthly → Yearly or back) adds the new period after the current end date, so no paid day is lost. Razorpay plans are one-time payments and never renew by themselves, so there is nothing to cancel.

### My plan (app)

A paid shop sees Profile → plan card → **My plan** (also what Upgrade opens once paid): plan name, end date and days left, where it was bought, renewal, and the plan's feature list.
- Windows/Mac (Razorpay, manual, coupon): **Renew or change plan** opens all plans; the new one starts when the current one ends.
- Google Play plan: **Manage in Google Play** opens Play's subscription page, where the owner cancels, upgrades or downgrades.
- A desktop-bought plan seen on Android: a note to renew or change it in the Windows or Mac app.

---

## 7. How to run

### Flutter app

```bash
cd app
flutter pub get
flutter run                         # connected device / emulator
flutter build apk --release --split-per-abi   # release APK
flutter build windows --release     # Windows (needs Visual Studio C++ workload)
```

**Backend URL override:**
```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```

### Laravel backend

```bash
cd backend
composer install
touch database/database.sqlite      # SQLite dev DB (gitignored)
cp .env.example .env               # set DB, ADMIN_EMAIL, ADMIN_PASSWORD, Razorpay keys, GROQ_API_KEY
php artisan migrate:fresh --seed    # schema + admin + plans + settings
php artisan medicines:import <csv>  # import master catalog (CSV path is required)
php artisan serve --host=0.0.0.0 --port=8000
php artisan queue:work database   # needed for AI invoice reading
```

**AI invoice env:** `GROQ_API_KEY` (required for invoice scans), `GROQ_MODEL=qwen/qwen3.8-27b`; optional `GROQ_TEXT_MODEL` (`openai/gpt-oss-120b`, reads PDFs that have text), `GROQ_TEXT_MAX_TOKENS` (16384), `GROQ_MAX_TOKENS` (8192; the model allows 16384), `GROQ_TIMEOUT` (120 s), `GROQ_BASE_URL` (`https://api.groq.com/openai/v1`), `DB_QUEUE_RETRY_AFTER=600`. PDF scans need `pdftotext` (poppler-utils) for PDFs with text inside, and php-imagick + Ghostscript with an ImageMagick policy that allows reading PDF for scanned ones. Photos (and scanned PDF pages) are read with **Tesseract OCR** (`tesseract-ocr` + `tesseract-ocr-osd`, with php-imagick); without it they go to the vision model, which guesses small print.

- **Website:** `/` is the public one-page site (`resources/views/website.blade.php`, from the owner's Features and Benefits brochure, 17 Oct 2026)
- **Admin panel:** `/admin` → login at `/admin/login` with ADMIN_EMAIL / ADMIN_PASSWORD from `.env` (until 17 Oct 2026 the panel was at the site root)

### Tests

```bash
# Backend (166 tests: sync, catalog, browser payment, payment security, invoice scans, billing + GST maths incl. per-pack, admin)
cd backend && php artisan test   # accounting: parties, purchases, payments, returns, ledgers, GSTR

# App tests (417 tests - 416 pass, 1 skipped two-device test: repository, product stock, pack sizes + per-pack GST, expiry, status, auth token storage, invoice drafts/scan,
#   Excel/CSV import, billing (GST maths, FEFO, cart, invoice PDF, new-bill screen),
#   widget tests for Add/Edit + Home/Inventory + import wizard,
#   accessibility on every screen, add→alert smoke test)
cd app && flutter test

# Two-device integration (needs a running backend; skipped otherwise)
cd app && flutter test test/integration/
```

---

## 8. Task list

### Status at a glance (8 Oct 2026)

| Area | Status |
|------|--------|
| P0 / P0b Security | ✅ Done |
| P1 Products, batches, sync, Windows | 🔧 12/14 — remaining 2 need a Windows PC with Visual Studio and a real phone |
| P2 Onboarding (barcode lookup, Excel/CSV import, AI invoice reading) | ✅ Done |
| P3 GST billing | ✅ Done — a few decisions to confirm (§9) |
| P4 Accounting (parties, ledgers, payments, purchases, returns, GSTR, valuation, profit, expiry loss) | ✅ Done — decisions to confirm, GSTR needs CA review |
| Needs the owner | Windows build + installer, real-device tests (sync, notifications), deploy checklist (§10), brand-colour contrast decision (status pills, plan toggle), confirm billing/accounting decisions (§8 P3/P4, §9), CA review of GSTR output |

### P0 — Security cleanup ✅ Done

- [x] Remove hardcoded DB password and admin password from repo
- [x] Tests run on in-memory SQLite
- [x] Admin login via .env ADMIN_EMAIL / ADMIN_PASSWORD
- [x] ⚠️ Old passwords still in git history — rotate them

### P0b — Security fixes ✅ Done (Oct 2026)

- [x] Payments: no plan without a real Razorpay signature outside `APP_ENV` local/testing (`/order/create` → 503 without keys; `/payment/verify` and browser checkout refuse). Previously a blank Razorpay key in the admin panel let the app "pay" in test mode and get Premium for free
- [x] A used payment can't be replayed to restart a plan (each order activates exactly once, row-locked); `/payment/verify` reports the plan's real state
- [x] Legacy Google Play `/purchase/verify` fails closed (it accepted any token)
- [x] App: test-mode payment and the 7-tap Developer section exist only in debug builds; release shows "Payments are not available right now"
- [x] App: auth token in `flutter_secure_storage` (moved from shared_preferences on first launch); logs out only on a 401, never when offline; logout clears cached premium/trial
- [x] Verified with tests: logging in with another user's device_id can't take over their plan; forgot-password `dev_code` only in local/testing
- [x] A 401 during background sync, billing or invoice reading signs out (`AuthService.sessionRejected`); offline, timeouts and 5xx never do; unsynced changes stay on the device and upload when the same account signs in again; the login screen says the session expired (`test/session_expiry_test.dart`)
- [x] Local data is tied to the server user id, not the email (`sync_state.linked_account`): changing the email keeps everything and uploads waiting changes; an older email link migrates with no prompt (`test/account_link_test.dart`)
- [x] Another account signing in while the device has changes not uploaded: sync stops and the app asks — sign back in to that account (login pre-filled) or remove them after a confirmation; with nothing waiting, the old copy is cleared as before
- [x] Login / Forgot password loading spinners are visible (ink) on the disabled button

### P1 — Products, batches, sync, Windows 🔧 12/14 done

- [x] Server sync API: per-user shop; products, batches, stock movements; sync/status, sync/pull, sync/push; shop data isolation
- [x] Price safety: edit_version conflict check, price_changes audit table
- [x] App local DB v2: products, batches, inv_movements (stock ledger), outbox, sync_state; prices in paise
- [x] Sync engine: push outbox first, then pull changes; conflict → server value shown immediately, user's change held for "use theirs / keep mine"
- [x] Sync UI: badge (Synced / Syncing / Offline / Need attention), sync issues screen, new-device merge/discard prompt
- [x] Expiry notifications fix: 60-day lookahead scheduling, "daily reminder time" setting actually used
- [x] Master catalog growth: shop's new medicines auto-added (max 200/shop/day); medicines:import does upsert not truncate
- [x] Migration consolidation: add-column migrations merged into create migrations (fresh DB needed on deploy)
- [x] Fresh-schema cleanup: removed v1→v2 upgrade code, medicines_legacy, old supplier code
- [x] Product-wise screens: inventory shows batches grouped under medicine; product detail screen; low stock on product total, expiry on stocked batches
- [x] Admin panel cleanup: removed demo Customers/Stores/Medicines; added Shops page (list + detail with devices & products), Master catalog page, dashboard widgets (recent shops, growth, categories)
- [x] Desktop browser payment: app creates order, opens Razorpay page in browser, payment verified server-side, app auto-refreshes; 3 tests
- [ ] **Windows app build and installer verification** — desktop UI and an Inno Setup per-user installer recipe are in place (`app/tool/build_windows_installer.ps1`). Build and smoke-test on Windows with Visual Studio "Desktop development with C++" and the C++ ATL component; install Inno Setup 7 (or 6) to produce the setup executable.
- [ ] **Phone sync UI testing** — real-device test of sync flow (phone was disconnected)

### P2 — Onboarding ✅ Done

- [x] Barcode lookup: search shop products first, then master catalog
  - Inventory search has a scan button (camera on phones; on Windows a dialog a USB scanner types into). Shop's own product → opens it; else master-catalog match (`GET /medicines/search?barcode=`) → Add screen prefilled; else Add screen with only the barcode filled. The free-plan limit applies before a new medicine.
  - Add screen (new medicine only): after a scan, or Enter from a USB scanner in the barcode field, a barcode the shop already has offers "Add batch" to that product; a catalog match prefills name, manufacturer, unit and MRP (asks first if a name is already typed).
- [x] Excel/CSV import wizard: Settings → Data → "Import stock from Excel / CSV" (also on the empty Inventory)
  - Steps: pick .xlsx/.csv → sheet + header row (found automatically, even below title rows) → match columns (auto-guessed from English and distributor headers: Item Name, Batch, Exp, MRP, Qty, Pack, Rate, Mfr, Closing Stock, PTR…, checked against the column's values) → check every row (what imports, what is skipped and why) → import with progress and a results screen
  - Parsing/validation in `app/lib/services/import/` (pure Dart, runs in a background isolate): format detected from content (CSV in UTF-8/UTF-16/Latin-1 with `,` `;` tab `|`; .xlsx via `archive` + `xml`; old .xls/.ods get a clear message); dates dd/MM/yyyy, dd-MM-yy, MM/yy, MMM-yy, dd-MMM-yyyy, yyyy-MM-dd and Excel serials (month-only expiry = end of month); prices like ₹1,234.50 / 45/- / 1,00,000; "10+2" qty = 12; units from pack text (10's/1x10 → Strips, 100ML → Bottles)
  - Rows join an existing medicine with the same name when maker/unit agree; same medicine + batch (or same expiry without batch) = duplicate → skip or add quantity; zero-qty rows skipped by default; free-plan limit explained before importing
  - Saved in one transaction via `MedicineRepository.importStock` (products, batches, opening/purchase movements, outbox — same as adding by hand). The old fixed-column CSV import is removed; JSON backup restore kept
- [x] AI invoice reading (server-side): photo/PDF → extract purchase entry
  - `POST /invoices/scan` (photo ≤7 MB / PDF ≤10 MB; trial or paid plan; 30/min and 100/day per account, so a pile of bills can be uploaded at once) → queued `ProcessInvoiceScan` job reads it with Groq (`qwen/qwen3.8-27b` vision, OpenAI-compatible chat completions, strict JSON schema via `response_format`) → `GET /invoices/scan/{id}`, shop-scoped. `GET /invoices/scans` lists the shop's bills not yet added or removed (no lines); `POST /invoices/scan/{id}/close` takes one off the list (after adding it to stock, or removing it); `POST /invoices/scan/{id}/retry` reads a failed one's file again. The worker reads bills in turn: a busy or limited Groq is waited out for up to 24 h (15 s, 30 s, ... then every 5 min), a reply with no lines or broken JSON is read again at once (3 reads), and a scan counts as stuck only when nothing on the queue has moved for 15 min. Replaced Claude on 16 Oct 2026 (owner's decision). Since 17 Oct a PDF made by billing software is read from **its own text** (`PdfText`: `pdftotext -layout`) by `openai/gpt-oss-120b` (reasoning_effort low): exact characters, every batch right on the 5 sample bills, 48 lines in ~14 s, about a fifth of the image cost. Since 18 Oct photos, and PDFs that are only a scan (under 200 letters/digits of text), are read with **Tesseract OCR** (`ImageText`: EXIF turn, enlarged to 2600 px, grey, turned upright by Tesseract's direction check or, when it is unsure, by reading the middle each way round, straightened; `--psm 6`) and that text goes to `gpt-oss-120b` (reasoning medium). The vision model saw a phone photo shrunk to ~1000 px and made up batch numbers, quantities and medicines (a customer's bill: 42% and 5% of fields right); with OCR 100% and 91% (the second a sideways WhatsApp copy). A photo OCR can't read fails as `unreadable` ("take it again"), not guessed. Each line's printed amount is asked for too: a quantity that doesn't fit qty × rate (a handwritten tick read as a digit) is worked out from it, and a line where nothing fits is named in the notes. Measure changes with `php artisan invoices:evaluate` over real bills in `storage/app/invoice-samples` (git-ignored; NAME.jpg + NAME.truth.json). Only without Tesseract on the server do photos go to the vision model. The vision model takes images only: a scanned PDF is turned into one JPEG per page on the server (`PdfToImages`: Imagick + Ghostscript, 170 dpi, flattened on white, q85), at most 3 pages; a photo over 3 MB (or a WebP) is re-encoded as a smaller JPEG with GD
  - Dates/numbers/GSTIN/HSN normalised; each line matched to the shop's products and the master catalog (barcode, then exact name, then loose name); retries with backoff; clear failure codes (`not_configured`, `refused`, `too_long`, `unreadable_output`, `no_items`, `auth`, `busy`, `too_many_pages`, `pdf_unsupported`, `stalled` after 15 min); files deleted after 30 days
  - **Supplier bills** screen (`supplier_bills_screen.dart`; from Purchases → Add supplier bill → Scan photos or PDFs, and Add Medicine → Scan invoice; owner's idea, 17 Oct 2026): pick **many** bills at once (camera, several photos or PDFs on phones; photos or PDFs on desktop), they upload straight away and the list shows each one as Waiting / Reading… / AI service busy, trying again by itself / Ready to check · N items / the reason it failed (Try again, Remove). The list refreshes every 5 s while something is being read; staff can leave and come back. A ready bill opens the check screen below; adding it to stock takes it off the list. Read bills always wait for a check (owner's decision: no automatic adding).
  - Check screen (`invoice_scan_screen.dart`): online-only; editable review (fix/remove lines, duplicate-batch warning) → adds through `MedicineProvider.addFromInvoice` → `MedicineRepository.insert` like a manual add (known medicine = new batch); free-plan limit respected
  - [x] Scanned HSN and GST% saved on new medicines (a known medicine keeps its own)

### P3 — GST billing ✅ Done (Oct 2026)

- [x] Counter sale screen ("New bill" on Home, Bills tab): FEFO — earliest-expiry batch with stock auto-selected, spills to the next batch, batch can be changed, expired batches never sold; qty/line discount, optional customer name/phone/GSTIN/state, payment cash/UPI/card/credit (credit needs a customer name)
- [x] Tax calculation from MRP-inclusive prices: CGST = SGST intra-state, IGST inter-state (customer state ≠ shop state); half-up paise rounding, total rounded to the rupee; same maths in the app preview (`app/lib/domain/gst.dart`) and the server (`App\Support\GstMath`), with shared test vectors
- [x] Invoice PDF: A4 tax invoice + 80mm thermal receipt (shop details, GSTIN, HSN/batch/expiry, GST summary by rate, amount in words, round-off); ₹ printed via embedded GoogleSansFlex subsets (also fixes the reports PDF)
- [x] WhatsApp sharing: PDF via the share sheet; on phones a wa.me text summary to the customer's number
- [x] **Online-only billing**: `POST /bills` with a device-made uuid (retry-safe: a repeat returns the same bill); gap-free invoice numbers per shop per FY, `PREFIX/26-27/000042` (prefix ≤3 letters/digits, default `INV`, so the number fits GST's 16 characters), allocated under a shop row lock; a refused bill uses no number
- [x] Price re-verification: any batch edit since the device loaded it → 409, the line shows "₹X is now ₹Y", accept and retry; 422 shows stock left or an expired/deleted batch
- [x] Internet check: offline → bill screen blocked; inventory keeps working offline. After a bill the app syncs so local stock drops
- [x] Bills tab: date range/search, reprint/share, cancel (stock back via `sale_cancel` movements, number stays used); Shop & invoice details screen (legal name, address, GSTIN — state filled from it, DL no., invoice prefix, default GST rate); HSN and GST rate on medicines; Filament: read-only Bills + Shop "Edit invoice details"
- Default GST 5% for products without a rate (owner decision: retail medicines, OTC, AYUSH, vaccines, devices and kits are 5%; set 0% per medicine for exempt life-saving drugs, blood, contraceptives). Decisions to confirm (see §9): phone bottom bar is now Home · Inventory · + · Bills · Alerts (Profile opens from the Home avatar; the desktop rail shows all); shops without a GSTIN print "INVOICE" with no tax breakup; bill dates/FY use India time

### P4 — Accounting ✅ Done (Oct 2026) — app: Settings → Accounts (Parties, Purchases, GST returns); Reports tabs

- [x] Parties: customers + suppliers in one table (type, phone, GSTIN → state, address, opening balance; **+ = owed to the shop, − = shop owes**; one party per GSTIN); CRUD API, app list/search/balance, detail, add/edit; Filament read-only Parties
- [x] Bills link to a customer party (picker / add on New bill fills the customer); credit bills need one; cash bills still take a typed name
- [x] Purchases (supplier bills): the **server** creates/attaches batches and records `purchase` / `purchase_free` movements, which devices pull — stock is counted once; retry-safe uuid; the same supplier invoice can't be entered twice; input CGST/SGST or IGST by supplier state; cancel takes the stock out (`purchase_cancel`; refused once sold, returned or paid). The AI invoice scan records a purchase when online with a supplier chosen (found by GSTIN), else adds stock locally as before
- [x] Ledgers: per-party running balance (opening, credit bills, purchases, payments in/out, credit notes on account, debit notes; cancelled ones left out); `GET /parties/{id}/ledger`; "Statement of account" PDF to print/share
- [x] Payments in/out: cash/UPI/card/bank/cheque, reference, date, notes, optionally against a credit bill / purchase (no over-allocation); cancel instead of delete
- [x] Sale returns: credit notes `CN/YY-YY/NNNNNN` (gap-free), qty ≤ sold − returned, stock back, GST reversed with GstMath, PDF. Purchase returns: debit notes `DN/...` against a purchase or from stock, stock out, input GST reversed. A bill with a credit note or payment can't be cancelled
- [x] GSTR-1 (B2B by GSTIN, B2CL, B2CS, CDNR/CDNUR, nil, HSN, documents) and GSTR-3B (outward tax, ITC less debit notes, set-off, cash payable) per month; app screen with month picker and CSV/JSON export, labelled "for review by your CA"
- [x] Accounting calls sign out on a 401, like billing
- Decisions to confirm (§9): only credit bills go on a party's account (cash/UPI/card don't); purchase rates are before GST and the total is rounded to the rupee (may differ from the supplier's printed total by paise); free goods can't be on debit notes; GSTR basis — B2CL = inter-state > ₹1,00,000, ITC by supplier invoice date, CN against B2CS netted, HSN summary uses the stock unit (not UQC), a bill cancelled after its month isn't adjusted — **have a CA review the GSTR output**
- [x] Stock valuation report (Reports → Valuation): stock per batch at purchase rate (cost) and MRP, by category; expired and near-expiry shown apart; as of today or any past date, worked out from the local stock ledger (works offline)
- [x] Profit calculation (Reports → Profit): `GET /reports/profit?from&to` (final bills less credit notes dated in the range, ≤366 days) — revenue = taxable value after discount, less returned taxable value; cost = sold qty less returned qty × batch purchase rate (excl. GST, current rate); by-day totals use bill and return dates; product/category totals and unknown-cost sales are net of returns
- [x] Expiry loss tracking (Reports → Expiry): value expiring in 30/60/90 days; expired-unsold value per expiry month (written off vs still on the shelf); "Write off" records an `expiry_writeoff` movement through the repository + outbox so it syncs and leaves valuation. PDF (₹ font) + CSV export per tab
  - To confirm: purchase rate is excl. GST (the manual field may need an "(excl. GST)" hint); profit uses the batch's current purchase rate and ignores free-quantity schemes; expiry loss grouped by expiry month
- [x] Profit-report follow-up (10 Oct): sale returns subtract qty, taxable revenue, customer sales and batch cost on the credit note date; a credit note appears in its own date range even when its bill is earlier

### P5 — Pack sizes ✅ Done (8 Oct 2026)

- [x] `pack_size` is a real per-medicine field: "Tablets per strip" / "Capsules per strip" / "ML per bottle" on Add/Edit (shown for piece units), prefilled from the master catalog's pack label ("strip of 10 tablets"), the AI invoice's pack text (the shop's own pack size wins for a known medicine) and the import wizard's pack column; synced like any product field
- [x] Add/Edit with a pack size: stock as **Strips + Loose tablets** ("= 63 tablets in stock"), purchase price and MRP **per strip**; stored per tablet. Clearing the pack size (or choosing a whole-pack unit) switches back to a plain quantity, converting what was typed
- [x] New bill: search results show "23 Tablets (2 strips + 3 tablets) · MRP ₹3.00 (₹30.00/strip)"; quantity dialog takes strips + loose; "− 1 strip / + 1 strip" buttons; the line reads "= 2 strips + 3 tablets"
- [x] Bill detail, A4 invoice and 80 mm receipt print the strips + loose breakdown under the item; the server copies `pack_size` onto `bill_items` (migration edited in place — fresh DB, as per §9)
- [x] Product detail and batch detail show the breakdown; tests: `pack_size_test`, Add/Edit widget tests (enter, edit, clear, catalog), cart, draft, repository, PDF, backend billing
- [x] Per-pack pricing (8 Oct): batch MRP and purchase rate are per strip when the pack size applies (see §3 "Prices are per price pack"); `GstMath.line` / `GstMath::line` and `purchaseLine` take `packSize` and round once per line; valuation, expiry loss, profit, sale returns (`sale_return_items.pack_size`), purchases from invoices (`lines.*.product.pack_size` now validated and saved) and the catalog price all follow. Shared vectors added to `gst_math_test.dart` / `GstMathTest.php`
- [x] Unit change with stock (9 Oct): changing a medicine between a whole-pack unit (Strips, Bottles…) and pieces (Tablets, Capsules, ML) asks first ("It has 16 strips in stock across 2 batches. At 15 tablets a strip, that becomes 240 tablets. Prices stay per strip.") and converts every batch with synced 'adjust' movements; Tablets → Strips is refused while any batch has loose tablets, and needs the pack size

### Journey follow-ups ✅ (9 Oct 2026)

- [x] **Purchases typed by hand**: Purchases → "Add supplier bill" → *Type the bill* (or *Scan a photo or PDF*). The typed bill uses the scan's review screen from an empty bill: "Add item" per medicine (packs, free, pack size, rate and MRP per pack, batch, expiry), matched to the shop's medicines by name; supplier, invoice no./date, duplicate-invoice check and "Record purchase" as for a scan
- [x] Typed purchase lines can override GST % and HSN; leaving GST at "Medicine / shop default" preserves the product rate or shop default
- [x] **Reports reachable**: Profile → Accounts → Reports, and the Home "Stock value" card; open during the trial
- [x] Home summary cards took no taps on their top 40px (overlap with the header was a separate list item)
- [x] Plan re-checked while the app stays open (resume + hourly; lock at the trial-end moment); Reports overview counts medicines, not batches; bill dialogs no longer crash on close
- [x] Journey follow-ups, round 2 (9 Oct): a strip medicine goes on a bill a strip at a time (or what's left); "Low-stock at (strips)" in strips mode; expiry typed as MM/YY (month's last day, "Pick a day" for full dates) and the app locale en-IN (day/month/year); passwords 8 characters in the app as on the server; switching plan re-applies the coupon
- [x] Hindi removed (owner's decision, 9 Oct): the app is English only; the unused l10n files (17 strings) and the language setting are gone

### Desktop layouts ✅ (16 Oct 2026)

- [x] On a PC window the main tabs no longer show the phone's single column of cards in a centred 1200 px strip. They use the window: Home is a dashboard (four numbers in a row, "Needs attention" as a table beside Quick actions); Inventory and Bills are tables with column headings (search and filters on one line, a row opens the medicine / bill); Alerts shows Expired, Expiring soon and Low on stock side by side; Profile puts its settings in two columns. Phones are unchanged. Shared pieces in `widgets/desktop_kit.dart`
- [x] Alerts opened from Home has a Back button (header shown in the "All good" state too)
- [x] Invoice scan on Windows: a photo chosen as a file is shrunk in the app (longest side 2576 px, JPEG q90, `services/image_downscale.dart`) before upload, as the phone picker already did; a failed scan always shows the server's reason (the offline notice replaced it whenever sync thought it was offline, so the screen just went back to "Choose a photo or PDF")
- [x] Profile photo on Windows: the picker there ignores the 512 px / quality hints and allows BMP/GIF/TIFF, so the full original went up and the server refused it. `AuthService.uploadAvatar` now always shrinks the picture to 512 px and re-encodes it as JPEG (q85) before uploading
- [x] Desktop accessibility: the rail's "Add medicine" uses ink on orange (white was 2.8:1); the version line on Profile is a 48 px target; the five tabs are checked for targets, labels and contrast at 1440 px and for overflow at 1000×640 with 1.3× text
- [x] Parties, Purchases, Reports and GST returns were only under Profile → Accounts, where owners could not find them. The desktop rail now has them as tabs (Home, Inventory, Bills, Parties, Purchases, Reports, GST returns, Alerts, Profile; the rail scrolls on short windows), with no back arrow and a page-sized title; each loads fresh when opened. Phones keep the 4-tab bar and get a "Business" section on Home with four tiles opening the same screens. Still to do: drop Profile → Accounts on desktop now the rail has them

### Bill follow-ups (16 Oct 2026)

- [x] **Save PDF** on a bill (A4 or 80 mm): a PC asks where with the Save dialog and writes the file; Android opens the system Save dialog (Downloads, Drive, ...) through a small `medikabiz/files` channel in `MainActivity` (no storage permission). The snackbar says where it went
- [x] The WhatsApp / share text names the customer after the invoice line ("Customer: Alok (9650645839)", phone when there is one); walk-in bills have no customer line
- [x] Shop & invoice details gain optional **Email**, **FSSAI licence no.** (14 digits) and the **registered pharmacist** (name, qualification, registration no., registration date picked from a calendar, shown dd MMM yyyy). Server: `shops` columns + `ShopDetails` rules (email validated, date `Y-m-d` not in the future), copied into each bill's `seller` snapshot; Filament shop view and "Edit invoice details" have them. The A4 invoice and 80 mm receipt print each one under the D.L. No. only when filled
- [x] **Part payment at billing**: New bill has "Amount received" (empty = paid in full). Less than the total makes it a credit bill for the rest: it needs the customer's account, and the part taken is recorded with the bill (same transaction) as a payment in against it (`party_payments.at_billing`), so the existing ledger does the rest. `POST /bills` takes `received_paise` (422 `received_exceeds_total`, `party_required`; Credit = nothing received). Bills carry `paid_paise` / `balance_paise` (list via correlated sub-queries, no query per bill) and `received_paise` / `received_mode`; `GET /bills?due=1` lists bills with money due; the summary has `due_count` / `due_paise`
- [x] Bills list: "Due ₹X" pill, a "Balance due" card and a **Pending** chip (all bills with money due, any date). Bill detail: "Part paid · ₹X due" / "Credit - to be paid" / "Paid", Paid and Balance due under the total, and **Mark as paid** (button and ⋮ menu) opening the payment screen for that bill with the balance filled in (can be changed for a part payment). The invoice PDF and WhatsApp text show Paid / Balance due instead of "Paid by: Credit"
- [x] Cancelling a part-paid bill also cancels the payment taken at the counter; it is still refused while a later collection against it is active (`has_payments`)
- [x] **Edit bill** (bill ⋮ menu: Edit bill, Mark as paid, Cancel bill — no Delete): the counter screen opens as "Edit INV/…" filled from the bill (medicines with their quantity, discount and first batch; the bill's own units count as in stock again; customer, account, payment and amount received), "Save changes" sends `PATCH /bills/{id}` (also PUT) with the same body as a new bill. The server, in one transaction: refuses cancelled bills (`bill_cancelled`) and bills with a credit note (`has_returns`), puts the old lines' stock back with `sale_edit` movements, checks and prices the new lines like a new bill (409 stale price, 422 stock — counting the units the bill already held), works out GST and totals again, keeps id, number, date and seller details, records `edited_at` / `edited_by`, and moves the counter payment to the new amount received; payments collected later must still fit the new total (`payments_exceed_total`) and keep the bill on that customer's account (`has_payments`). The answer carries the new stock (applied at once, like cancel); other devices get the movements through the normal sync pull. Bill detail shows "Edited <date>". The discount button on a bill line no longer overflows a narrow phone

### Google Play release (13 Nov 2026)
- [x] Foundation wording removed from website and legal pages; the provider is "Medikabiz"
- [x] App id `com.medikabiz.app` (was `com.medstock.med_stock`), pinned by a test
- [x] Manifest: no `USE_EXACT_ALARM` / `SCHEDULE_EXACT_ALARM` (reminders are inexact); no plain http in release
- [x] Delete account: Profile → Delete account (password) and the web page `/delete-account`; server deletes the shop and its files
- [x] Google Play Billing replaces Razorpay: server verification + acknowledgement, RTDN, app purchase flow, Windows "buy on the phone"
- [x] Legal pages: Google Play payments, auto-renewal and cancelling in Play, refunds through Google
- [ ] Play Console: create the app, products, store listing, Data safety, content rating, app access (reviewer account with a plan) — see `docs/PLAY_STORE_RELEASE.md`
- [ ] Internal testing track: buy, restore, cancel and refund with a licence tester on a real phone

### Owner feedback, 3 Dec 2026
- [x] Required fields: the `*` is red (`FieldLabel` in `ui_kit.dart`) and read out as "required"; a party's name is marked required
- [x] About screen (Profile → Support → About Medikabiz): version, WhatsApp/call/email/website, address, policies; contact details pinned to `backend/config/legal.php` by a test. Profile showed "v1.0.0" (hard-coded) — the version now comes from `AppInfo`, pinned to `pubspec.yaml`
- [x] Bill line discount in % or ₹: the Discount dialog has "% off MRP" / "₹ off"; rupees off a medicine are shared over its batches by amount (last takes the rest); never more than the price (app blocks, server 422 `discount_exceeds_amount`); a part return gives back its share of the rupees; bill detail, A4/80 mm and credit notes print "₹20.00" or "10%". Same maths in `gst.dart`/`GstMath.php` with shared vectors
- [x] Supplier (party) on each stock entry: "Bought from" on the medicine form (optional; picked from the parties synced to the device, works offline; "Add new supplier" needs the internet); medicine detail and batch rows show it; supplier-bill stock gets the bill's supplier on the server. Server migration `2026_12_03_000001_add_supplier_to_batches` (gives existing parties new versions so synced devices pull them); app DB version 2
- [x] Schedule H / H1 / X / NRx medicines: "Prescription schedule" on the medicine form (`products.schedule`, syncs); a bill with one asks for patient name + address, doctor name + registration no. (Rx no. optional) — app blocks, server 422 `prescription_required` (create and edit). Recent doctors/patients on this device are one tap (`RecentPrescriptions`). Each bill line keeps the schedule it had when sold; bill detail and A4/80 mm invoices print the prescription. Reports → Prescriptions (`GET /prescription-register?from&to&schedule`) lists every such sale with returns and cancelled bills marked; PDF/CSV export. Server migration `2026_12_03_000002_add_prescriptions`; app DB version 3
- [x] Plans and lost devices: Monthly/Yearly toggle was already on the plans list. My plan (Android, Play subscription) → "Change plan" buys the other plan as a Play plan change (`ChangeSubscriptionParam`, time proration: unused days credited, old one ends); paid with another Google account → says so. "Cancel in Google Play" stops renewal. Buying lifetime (or any Play plan Google didn't link) while a subscription renews: the server stops the old renewal (`:cancel`), so nobody pays twice. "Lost your phone?" on My plan. Profile → Signed-in devices lists every sign-in (`GET /auth/devices`, platform sent at login) and signs one out (`DELETE /auth/devices/{id}`). Admin: "Sign out all devices" (user) and "Stop Google Play renewal" (entitlement). Migration `2026_12_04_000001_add_device_to_api_tokens`
- [x] Coupons on Windows/Mac: checked end to end (`CouponJourneyTest`: made in the admin panel → applied → order at the lowered price → paid → use counted; used up, other plan, expired refused; phones can't start an order, `desktop_only`; Android shows no coupon box). Fixed: a coupon that ran out or expired between "Apply" and "Continue" was quietly dropped and the full price charged — `order/create` now refuses it (422 `coupon_invalid`) and the app says why and shows the full price

### 4 Dec 2026
- [x] Google Analytics (Firebase, project `medikabiz-app`, GA4 stream 16475988192) in the Android app only: app opens, sessions, screens (`services/analytics.dart`, `FirebaseAnalyticsObserver`). Privacy policy says so. Play Console Data safety must declare App activity + Device or other IDs (analytics)
- [x] Alok's WhatsApp requests (group "MedikaBiz Dev - Akash Sir", export with `python3 docs/whatsapp/sync.py`, `group.txt` gitignored):
  - Lifetime plan no longer sold (migration turns `premium_lifetime` off; past buyers still restore it; Play catalog sync no longer lists it). Deactivate the product in Play Console and drop "lifetime" from the Play listing text
  - Support email is medikabiz@gmail.com (app About, website, emails; check the admin setting `support_email` and `.env` `LEGAL_EMAIL` on the server)
  - Website: Google Analytics tag G-FL7K967QCK on every page (cookie policy lists `_ga`), Facebook / Instagram / LinkedIn / YouTube as brand-coloured icons under the foundation line in the footer (9 Dec 2026), "A venture of Yatharthvadi Foundation" with its logo (footer and app About)
  - Bills say "Made with Medikabiz · www.medikabiz.com" (A4, receipt, WhatsApp text)
  - Customer list: WhatsApp button on every party with a phone
- [x] Website About page (`/about`, linked from header and footer): what Medikabiz is and who is behind it.
- [x] Installation Guide page (`/installation-guide`, linked in the footer) with a PDF to download. The PDF is made from `docs/guide/guide.html` (command in the file); copy it to `backend/public/guide/` too
- [x] Floating WhatsApp button (bottom right) on every website page for customer support, to +91 70537 92466 (`config/legal.php` `whatsapp`), with the message "Hello, I need help with Medikabiz" (Alok, 12 Dec 2026). It comes with the footer partial, so new pages get it too
- [x] One download link, `medikabiz.com/get` (Android → Google Play, Windows → installer, else → `/#download`), and its QR code on the website (Download section) and for print (`docs/medikabiz-download-qr.png`)
- [x] Sign-up (Alok, 14 Dec 2026): mobile number is required (10 digits starting 6–9; +91, 0, spaces and dashes are fine, stored as the 10 digits), and "I agree to the Terms of use" must be ticked (the link opens `/terms`). App blocks until both are right; server refuses a missing or wrong number and `terms_accepted: false`. Older app versions, which have no tick, can still sign up but now need the number. When the terms were accepted is not stored (owner's decision: no migration for it)
- [x] Admin → Users (15 Dec 2026): each user's plan as a badge (Monthly / Yearly / Lifetime premium, Free trial, Plan ended, Trial ended) with its date, a Plan filter, and what they paid. Razorpay amounts are the recorded payments added up; Google Play amounts are not stored, so a Play user shows the plan's current price, labelled "Google Play plan price"
- [x] Referral codes for MRs (Alok, 15 Dec 2026): Admin → Subscriptions → Referral codes generates them (`MB` + 4 letters/digits) or takes one typed by the admin (4–20 letters/digits), switches them off, deletes unused ones (one or many; a code with users can't be deleted) and counts per code: sign-ups, on free trial, bought monthly, bought yearly. Bought = paid on Google Play or Razorpay, even if it has ended since; a plan given by an admin does not count. Google Play test purchases do count. A code opens the list of its users with plan and price; Excel export has both. A code's own page, the codes ticked in the list, and the Users list (its filters apply) also export users for chosen dates, by sign-up or by when the plan was bought (Razorpay: latest paid order; Google Play: first purchase log of its token, renewals don't change it). MR names and commission are kept by the owner in Excel, not here. Sign-up has an optional "Referral code"; a wrong or switched-off one is refused. Users list: code column, filter, and a tag button to set the code of a user who forgot it. Migration `2026_12_15_000001_create_referral_codes` must run **before** the other files go live: without it the Users and Referral codes pages fail (sign-up without a code still works). Run `php artisan optimize:clear` after the upload, or the new menu and routes stay hidden
- [x] Fix (16 Dec 2026): on the live server every Razorpay payment was taken but the plan stayed off ("Trial ended"). Its `entitlements` table was created while Razorpay was removed (13 Nov – 2 Dec) and had no `razorpay_payment_id` / `razorpay_order_id`; the 1 Dec repair added only `coupon_id`. Migration `2026_12_16_000001_repair_missing_entitlement_razorpay_columns` adds them. Orders paid before it ran must be activated once by hand: the app only re-checks orders of the last 3 days
- [x] Website (14 Dec 2026): own 404 page (`errors/404.blade.php`; the API still answers in JSON); the four download buttons are the same size

### Onboarding and payments audit (4 Dec 2026)
- [x] Razorpay: a paid order whose browser never came back starts the plan on the next refresh (`/auth/me`, `/entitlement` ask Razorpay about open orders of the last 3 days)
- [x] Razorpay plan no longer overwritten by Google's notices for an old Play token
- [x] Lock screen: refresh says what it found; "Log out" button beside the login email (was "Use another account"; Alok, 13 Dec 2026); wording fits an ended plan
- [x] Changes refused for the free-plan limit are retried when a plan starts
- [x] Payment start shows the server's reason; Restore with nothing says so; Forgot password offers WhatsApp help
- [x] Sign-up answers before the welcome emails (sent after the response; SMTP timeout 5 s)
- [x] Website and header "Start free trial" / plan buttons download the app (`/get`); My plan on Windows: "Cancel in Google Play" + change on the phone
- [ ] Server settings only the owner can do (§10): `APP_ENV=production` + `APP_DEBUG=false`, Razorpay live keys, SMTP mail, Google Play service account + RTDN, queue worker
- [ ] Later (not onboarding/payments): counter billing and stock findings from the same audit — retry after a save timeout, barcode scanner focus, schedule changed on another device, edit-medicine stock overwrite, default expiry on a new batch, pack-size change on other batches, purchase return from stock

### Remaining from original task list

- [ ] Verify notification reliability under battery optimization (real OEM device test)
- [x] ~~Supplier management UI~~ — replaced by P4 parties (customers + suppliers)
- [x] ~~Bulk CSV import of medicines~~ → replaced by the P2 import wizard
- [x] Accessibility audit: 48dp touch targets (`TapTarget` in ui_kit), screen-reader names and statuses in words, muted text raised to AA (`#5B726F`), no overflow at 1.3x/1.5x text; enforced by `test/widget/accessibility_test.dart` (a new undersized or unlabelled button fails it)
- [x] Accessibility coverage for screens added since the audit (billing, invoice scan + review, all import wizard steps, signed-in Profile): 48dp targets, labels, contrast, no overflow at 1.3x/1.5x, spoken statuses and amounts
- [~] Contrast in brand colours: orange buttons, FABs and badges use white text on a deeper same-hue orange, `AppColors.orangeButton` #D84000 (4.5:1; owner's decision, 16 Oct; brand #FF6B2C stays for logo/accents). Still ink-on-orange: the rail's "Add medicine" (main_shell) and Home's New bill button. Status pills (2.2–3.4:1) and the Subscribe plan toggle (4.0:1) still need a design decision
- [x] Contrast guideline on small muted text: 12–13 px `AppColors.muted` at weight 400/500 fails `textContrastGuideline` (it samples rendered pixels; the thin strokes never reach the full colour, so it reads ~1.35:1 against the canvas). Fixed by using w600 for the version line, the import file name and header-row hint, and the theme's `helperStyle`. Rule: muted text under 14 px is w600 or heavier
- [x] Widget tests (Add/Edit 14, Home/Inventory 8) + smoke test add → list → expiry alerts scheduled (`test/integration/smoke_add_to_alert_test.dart`, no server needed)
- [x] Fix: clearing a batch's manufacture date on Edit now saves (and syncs)
- [x] Final README update
- [x] Android release signing reads `android/key.properties` (falls back to the debug key when absent)
- [ ] Home-screen "today's expiries" widget (optional, only if doesn't raise minSdk)
- [x] My plan screen for paid shops (plan, end date, features, renew/change, Manage in Google Play) (2 Dec 2026)
- [x] Fix: buying a plan while one was running restarted it from today and lost the unused days; it now starts after the current end date (2 Dec 2026)
- [x] Fix: a Google Play (`google_play`) entitlement was not counted as paid in the app (2 Dec 2026)
- [x] Fix: desktop browser checkout for a shop already on a plan reported "paid" at once; it now waits for the plan to change (2 Dec 2026)
- [ ] Google Play Billing in the Android app (buying through Play; server `PurchaseController` exists)

---

## 9. Architecture decisions (locked in)

| Decision | Details |
|----------|---------|
| Server sync | All devices in a shop share data through the server |
| One login per shop | No staff roles yet; may add later |
| Price safety | `edit_version` conflict check + `price_changes` audit — no "main device", any device can edit prices |
| Payments | Android: **Google Play Billing** (13 Nov 2026). Windows and Mac: Razorpay browser checkout with admin coupons; `order/create` refuses Android/iOS devices (403 `desktop_only`) (owner's decision, 2 Dec 2026). A plan belongs to the account and unlocks all its devices |
| Offline billing | Blocked — Internet required for bills. Inventory works offline |
| Default GST rate | 5% (`default_gst_rate_bp` = 500) for products with no rate — decided by the owner. Per medicine: 0% for exempt drugs (life-saving list, blood, contraceptives); the picker offers 0/5/12/18/28%. Editable per shop |
| Invoice number | `PREFIX/YY-YY/NNNNNN`, prefix ≤3 chars (default `INV`), gap-free per shop per FY |
| Phone navigation | Home · Inventory · + · Bills · Alerts; Profile from the Home avatar — **confirm** |
| Party balance sign | + = party owes the shop (to collect), − = shop owes the party (to pay) — **confirm** |
| Purchases add stock on the server | A purchase entry creates the batches/movements server-side; devices pull them (never counted twice) |
| Bill refusal | Any edit to a batch since the device loaded it refuses the bill (409), even if the price is unchanged |
| Plan belongs to the account | A plan is the account's, not the phone's: a lost phone is signed out from any device; the plan carries on. Two Play plans never renew together (the server stops the replaced one) |
| Analytics | Android app only, Google Analytics for Firebase, usage only (screens, sessions); never stock, bills, customers or prices. Windows/Mac don't start Firebase |
| Prescription register | Kept on the server with the bills (never deleted, like invoices); the schedule is copied onto each bill line so a later change to the medicine doesn't rewrite the register. Cancelled bills stay listed, marked |
| Rupee discounts | A line with `discount_bp = 0` and `discount_paise > 0` had its discount in rupees (no new column); quantity changes keep the rupees as typed |
| Schema changes | Real shops are live (Dec 2026): new additive migrations on the server, an `_onUpgrade` step on the app (bump `_dbVersion`); never `migrate:fresh` or edit a past migration |
| Master catalog | Shop's new medicines auto-added without moderation (max 200/shop/day) |
| AI invoice | Server-side processing, not on-device |
| App look | Owner's decision (17 Oct 2026), from the HTML design board (option A of three): the logo's **navy and green**, as on medikabiz.com: navy headers and side menu, green (#007056) buttons and links, red/amber only for problems; fonts **Hanken Grotesk** (headings) + **Figtree** (text, has ₹ and →), bundled for offline use. Same features and layouts; screens restyled one by one |
| Bill quantity | Owner's decision (17 Oct 2026): one box for the quantity in tablets ("24"), read back under it as "= 1 strip + 9 tablets"; − and + (and ↑ ↓ on the computer) move a whole strip. Replaces the strips + loose dialog and the separate "± 1 strip" buttons. Phone bottom bar: Cash/UPI/Card/Credit, then the total with its GST, then Create bill, each on its own row |
| Log in / sign up look | Owner's decision (17 Oct 2026): on a computer a navy panel on the left (logo, "Your medical shop, in order.", three points); the form in a white card on the right. Phone: the form alone under the logo. Log in, sign up and forgot password share it; the log-in link reads "New to Medikabiz? Start free trial" |
| Dark mode | Owner's decision (18 Oct 2026): full dark mode, following the phone's or PC's setting (Profile → Theme to pick). Navy surfaces as on the website's dark bands; actions in the logo green with navy text on it. Screens take page, card, line, text and green from `AppColors`, which switch with the theme (`AppColorsScope`); the accessibility test checks every screen is dark and passes contrast |
| Bill photos | Owner's decision (18 Oct 2026): photos of supplier bills are read with Tesseract OCR on the server (free, no made-up characters), and the AI only sorts the text into lines; a photo too unclear to read asks for a retake instead of a guess |
| Barcodes | 18 Oct 2026: a scan of the QR / GS1 DataMatrix on a carton finds the medicine by the product number (GTIN) inside it, and a UPC-A matches its EAN-13; the camera reads only the formats on medicine packs, and zooms in on a small barcode |
| AI invoice provider | Owner's decision (16 Oct): **Groq** `qwen/qwen3.8-27b` (vision + strict JSON schema) **replaces** Claude — not switchable. 17 Oct: PDFs with text inside are read from their text by `openai/gpt-oss-120b` (exact, cheaper, production model; qwen3.8-27b is a Groq *preview* model). Scanned PDFs are converted to page images **on the server** (Imagick + Ghostscript); at most **3 pages** per scan (the model's image limit) — a longer PDF fails with `too_many_pages`, and a server that can't open PDFs fails with `pdf_unsupported` ("send a photo instead") |
| Pricing | Plan prices not finalized yet |
| Pack size | Per medicine (`products.pack_size`), never assumed; stock stays in pieces; strips + loose is an entry/display convenience. Only applies to Tablets / Capsules / ML |
| Prices per price pack | Batch MRP / purchase rate are per strip when the pack size applies, else per unit; line amounts = price × qty / pack, rounded once (both sides). Invoices print MRP and rate per strip with the quantity in tablets |
| Unit change with stock | Ask, then convert every batch ×/÷ pack size (owner's decision, 9 Oct); refused when not whole strips. Prices are per strip either way, so they stay |
| Part payment at billing | A bill not paid in full is stored as `payment_mode = credit` (on the customer's account); `cash`/`upi`/`card` always mean paid in full at the counter. The money taken at the counter is a `party_payments` row against the bill (`at_billing = true`, mode = how it was paid, reference = invoice no.), so balances, open documents, ledgers and "Mark as paid" all use the one existing ledger — no second balance is stored. Cancelling the bill cancels that row with it; later collections must be cancelled first |
| Editing and deleting bills | Owner's decision (16 Oct): bills are edited **in place** — same invoice number, date and seller details — with every line re-checked and re-priced at today's MRP like a new bill; the old lines' stock comes back as `sale_edit` movements. A bill with a credit note can't be edited (return or cancel instead). **No delete**: GST numbering must stay gap-free, so a wrong bill is cancelled (its number stays used). An edit changes the bill in the month it was made, so a bill already reported in a filed GSTR-1 needs an amendment there — **CA to confirm** |
| Saving files on Android | System Save dialog (`ACTION_CREATE_DOCUMENT`, Storage Access Framework) via the app's own `medikabiz/files` channel: works on every Android version without storage permissions and needs no extra package |
| Orange buttons | White text on `AppColors.orangeButton` (#D84000, 4.5:1, same hue as the brand orange); hover/press darken it. Brand #FF6B2C only where it is not behind text (owner's decision, 16 Oct) |
| Mouse cursor | The hand on everything clickable, the arrow when disabled (owner, 16 Oct). Flutter now defaults buttons/ink to the arrow on desktop, so the theme sets the cursor for buttons, FAB, menus, tabs, switches; each `InkWell` / dropdown passes `WidgetStateMouseCursor.clickable`; `TapTarget` and bare `GestureDetector`s add a `MouseRegion` |
| Distribution | Owner's decision (13 Nov 2026): the Android app goes to the **Google Play Store** (app id `com.medikabiz.app`, Play App Signing, our keystore is the upload key). Windows/Mac installers stay on the website |
| Desktop layout | Decided by width (`AdaptiveLayout.isDesktop`, ≥ 900 px), not by OS; the Windows window has a 900×620 minimum so it always gets the rail. Wide windows get their own layouts (tables, columns, full width), not the phone screens stretched or centred |
| Who runs the service | Owner's decision (13 Nov 2026): the website and legal pages name **Medikabiz** as the provider (`config/legal.php`), with the existing address and grievance officer. No Section 8 / social-work wording. Changed 4 Dec 2026 (Alok): one line "A venture of Yatharthvadi Foundation" with its logo, in the website footer and app About. Changed 11 Dec 2026 (Akash): in the website footer that line is at the bottom, without the logo, and links to yatharthvadi.org; the address is in the Contact column under the foundation's name. The About page (`/about`) gives the foundation's details (type, people, address, CIN and D-U-N-S, all in `config/legal.php`). The legal pages still name Medikabiz |
| Plans for sale | 4 Dec 2026 (Alok): Monthly and Yearly only; Lifetime turned off, past buyers keep it |

---

## 10. Deploy checklist (before going live)

- [ ] `php artisan migrate --force` (never `migrate:fresh`: real shops are on the live database)
- [ ] `php artisan medicines:import <csv>` (CSV path is now a required argument)
- [ ] Set `ADMIN_EMAIL` and `ADMIN_PASSWORD` in `.env`
- [ ] Set `APP_ENV=production` and `APP_DEBUG=false`, then `sudo -u www-data php artisan optimize`. **Still on as of 4 Dec 2026** (a bad URL shows a stack trace); with `APP_ENV` local/testing the forgot-password response also carries the reset code
- [ ] Run artisan as the web user (`sudo -u www-data php artisan …`) and `chown -R www-data:www-data storage bootstrap/cache` once; root-owned cache or log files make PHP fail. The server is Apache 2.4 (Ubuntu), not nginx
- [ ] Razorpay (Windows/Mac payments): live `razorpay_key_id` + `razorpay_key_secret` in Admin → App settings (they win over `.env`). **Test key `rzp_test_…` live as of 4 Dec 2026**: desktop customers can't pay
- [ ] Mail: `MAIL_MAILER=smtp`, `MAIL_HOST`, `MAIL_PORT`, `MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM_ADDRESS` (default `log` writes reset codes to laravel.log, so nobody can reset a password). Test "Forgot password" with your own account
- [ ] After each app build, upload `Medikabiz-Setup.exe` and `Medikabiz.dmg` to `public/downloads/` (git-ignored; `/get` and the download buttons serve them)
- [ ] Deleted files: uploading never removes old files. Delete what the repo deleted (e.g. `app/Filament/Pages/Dashboard.php`, removed 17 Oct, broke `route:cache` on 4 Dec)
- [ ] Google Play Billing: service-account key on the server (`GOOGLE_PLAY_CREDENTIALS`, outside the web root), its email invited in Play Console with "View financial data" + "Manage orders and subscriptions"; `GOOGLE_PLAY_RTDN_TOKEN` set and the Pub/Sub push subscription pointed at `https://www.medikabiz.com/api/v1/rtdn?token=…`; products `premium_monthly`, `premium_yearly` (subscriptions) and `premium_lifetime` (one-time) created and active in Play Console, ids matching the admin plans
- [ ] `composer audit` reports advisories in installed packages: update them (`composer update`, run the tests) before going live
- [ ] Rotate old DB password and admin password (exposed in git history)
- [x] Set Support WhatsApp number in admin panel (done by the owner, 16 Oct 2026)
- [ ] Log in to admin, verify Shops + Master catalog pages
- [ ] Check `https://www.medikabiz.com/privacy-policy` and `/delete-account` are live (both go into Play Console)
- [ ] Set `GROQ_API_KEY` (and `GROQ_MODEL=qwen/qwen3.8-27b`); keep `QUEUE_CONNECTION=database`. Check the Groq account's limits for the model (30 RPM / 8K tokens per minute on the base tier: one 3-page scan is ~6K input tokens)
- [ ] Invoice scans: on a live database made before 17 Oct 2026 add the column: `php artisan tinker --execute='Schema::table("invoice_scans", fn ($t) => $t->timestamp("closed_at")->nullable());'` (a fresh `migrate:fresh` has it)
- [ ] PDF scans: install poppler-utils (`apt install poppler-utils`; check `pdftotext -v`) for PDFs with text, and php-imagick and Ghostscript for scanned PDFs (Ubuntu: `apt install php8.4-imagick ghostscript`, then restart PHP-FPM and the queue worker; cPanel: enable `imagick` in Select PHP Version / EasyApache and ask the host for Ghostscript). Allow PDF reads in ImageMagick's `policy.xml` (Ubuntu ships `<policy domain="coder" rights="none" pattern="PDF" />` — change to `rights="read"`). Check: `php -r 'print_r(Imagick::queryFormats("PDF"));'` and `gs --version`
- [ ] Photo scans: `apt install tesseract-ocr tesseract-ocr-osd` (and php-imagick above), restart the queue worker; check `tesseract --version` and `tesseract --list-langs` (eng, osd)
- [ ] Groq plan: the free tier allows 200,000 tokens a day on `gpt-oss-120b` (~20-30 photographed bills a day for all shops) and 7,000 input tokens a minute; move to the Dev tier (pay as you go) before shops rely on scans
- [ ] Run the queue worker under supervisor as `user=www-data` (without a worker every supplier-bill scan fails after 15 min): `php artisan queue:work database --sleep=3 --tries=3 --timeout=330 --max-time=3600` (`autorestart=true`, `stopwaitsecs=360`); `php artisan queue:restart` after each deploy
- [ ] Raise upload limits to ~12 MB: PHP `upload_max_filesize` + `post_max_size` (currently 2 MB) and Apache `LimitRequestBody` if set
- [ ] Cron: `* * * * * php artisan schedule:run` (daily cleanup of old invoice scans)
- [x] Android: release keystore `app/android/app/medikabiz-release.jks` + `app/android/key.properties` made 17 Oct 2026 (both git-ignored; keep a backup — losing it means phones must uninstall to update) (`storePassword`, `keyPassword`, `keyAlias`, `storeFile` relative to `android/app`); without it release builds are signed with the debug key
- [ ] Build and test Windows installer (run `app/tool/build_windows_installer.ps1`; Visual Studio needs "Desktop development with C++" **and** the "C++ ATL for latest build tools" component, for flutter_secure_storage; Inno Setup 7 or 6 is also required)
  - `permission_handler` was removed (its Windows plugin passes `/await`, which Visual Studio 2026 rejects): `mobile_scanner` and `image_picker` ask for camera permission themselves, and `app_settings` opens the app's settings page. After pulling, run `flutter clean` before `flutter build windows`
- [ ] Cross-device testing: Windows ↔ phone sync, price conflicts, offline edits, USB barcode scanner

---

## 11. Commit history

Newest first. Run `git log --oneline` for the live state.

| SHA | Description |
|-----|-------------|
| `0b37e34` | App: accounting calls sign out on a 401, like billing |
| `e8b09b7` | App tests: accounting logic, accounts screens, scan-to-purchase, a11y |
| `3d183ef` | App: accounts - parties, ledgers, payments, purchases, returns, GST reports |
| `4d579bd` | Backend: P4 accounting - parties, purchases, payments, returns, ledgers, GSTR-1/3B |
| `48770bf` | App: visible loading spinner on Log in and Send reset code |
| `4ff9f15` | App: tie local data to the account id, ask before dropping unsynced changes |
| `94bb058` | App: Reports - stock valuation, profit and expiry loss tabs |
| `5af1b98` | App: invoice scan saves HSN and GST rate per line |
| `50c2d57` | Backend: profit report endpoint (GET /reports/profit) |
| `dd734bf` | Docs: sync 401, a11y coverage |
| `e16b12c` | App: accessibility coverage for billing, invoice scan, import wizard |
| `145e2a0` | App: a 401 from sync, billing or invoice reading signs out |
| `5d8836b` | Docs: P3 GST billing done |
| `8ad5fe8` | App: New bill button contrast; tests follow billing + secure token |
| `d53c7f0` | App: GST billing — counter sale, invoices (A4 + 80 mm), bills list |
| `fc395d5` | Backend: GST billing — bills API, invoice series, Filament Bills |
| `ea61dfa` | Docs: import wizard done (P2 complete) |
| `893fddf` | App: Excel/CSV stock import wizard |
| `910f0d6` | Android release signing from key.properties; docs |
| `ad51dd5` | README: final update |
| `70eadeb` | App a11y: 48dp touch targets, screen-reader names, AA muted text, large text |
| `e289628` | App a11y: password toggles and settings switches named; auth links wrap |
| `17774cd` | App tests: widget tests Add/Edit, Home, Inventory + add-to-alert smoke test |
| `6dcc51b` | App: clearing a batch's manufacture date now saves |
| `af5ddf3` | Docs: AI invoice reading |
| `fb518f9` | AI invoice reading: server-side Claude extraction + app review screen |
| `d3bfa60` | Docs: security fixes, deploy notes |
| `c6b15b4` | Security: payment bypasses closed, debug-only test tools, secure token storage |
| `7edea47` | App: barcode lookup — shop products first, then master catalog |
| `bd2caa4` | Docs unified into docs/MEDIKABIZ.md |
| `1635c23` | App: Windows desktop support (build pending Visual Studio) |
| `e7ce9e4` | Payments: desktop browser checkout |
| `a778ff0` | Admin: demo tables removed; Shops + Master catalog pages |
| `0e6f92d` | App: product-wise inventory, batches under medicine |
| `b39db8b` | Migrations consolidated into create migrations |
| `1c62cfe` | Master catalog grows from shop medicines |
| `1f43cd0` | App: fresh local schema, v1 migration + legacy code removed |
| `c0914ab` | App: expiry alerts on time; reminder time setting works |
| `0f09f45` | App: sync badge, conflicts screen, merge prompt |
| `ae322c0` | App: sync engine (push, pull, conflicts) |
| `80ef687` | Sync: conflict check on edit_version |
| `4cc408a` | App: local DB v2 (products, batches, ledger, outbox) |
| `1996006` | Backend: shops, product/batch inventory, sync API |
| `64a61ee` | Security: hardcoded DB/admin passwords removed |
| `a834f6a` | Trial days by calendar date; "Low" without "In stock" |
| `0e9eca5` | Support chat + feedback via WhatsApp |
| `fc8a13c` | Inventory status filters (All / Low / Expiring / Expired) |
| `833f568` | Snackbars above bottom bar |
| `53fb762` | Profile photo upload/replace/remove |
| `9b8da5c` | Profile: Log out above bottom bar |
| `09d9d4f` | Block future mfg date and mfg-before-expiry |
| `3e7a3cf` | ml unit shows ML; edit removes old "Required" |
| `0d79744` | Paywall/checkout polish, logo, splash |
| `2666e93` | Payment + logo changes re-applied |

---

## 12. How to resume in a new session

1. Read this file (`docs/MEDIKABIZ.md`).
2. Check the task list in §8 — find the first unchecked item.
3. Run `git log --oneline -5` to see what was last done.
4. Continue from the next unchecked task.
