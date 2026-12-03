# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

@AGENTS.md

`AGENTS.md` (imported above) holds the owner's working rules, gotchas and open work.
`docs/MEDIKABIZ.md` is the source of truth for architecture, data model, sync
protocol, API, task list (§8), locked decisions (§9) and deploy checklist (§10).
Read the relevant section before changing behaviour, and update §8/§9 when
behaviour or a decision changes.

## Commands

Toolchain: Flutter 3.47.6 (what CI uses; the README's 3.44.4 is out of date), PHP 8.4, Composer 2.

```bash
# Backend (backend/) — tests run on in-memory SQLite
php artisan test                                  # all tests
php artisan test --filter=SyncApiTest             # one class
php artisan test --filter=test_method_name        # one method
php artisan migrate:fresh --seed                  # rebuild dev DB (database/database.sqlite)
php artisan serve --host=0.0.0.0 --port=8000      # API at /api/v1, admin at /admin

# App (app/)
flutter analyze                                   # must report no issues
flutter test                                      # all tests (one is skipped without a server)
flutter test test/gst_math_test.dart              # one file
flutter test test/new_bill_screen_test.dart --plain-name "part of a test name"
flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
flutter build appbundle --release                 # Play Store (needs android/key.properties)

# Two-device sync integration test (needs the backend running)
flutter test test/integration/sync_two_devices_test.dart \
  --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1 --dart-define=SYNC_IT=true

# Windows installer (repo root, PowerShell, needs Inno Setup)
./app/tool/build_windows_installer.ps1            # -SkipBuild to package an existing build
```

CI (`.github/workflows/checks.yml`) runs `php artisan test`, `flutter analyze` and
`flutter test` on Ubuntu for every push; `windows-installer.yml` builds the
installer on pushes to `main` and checks a `v*` tag matches `version:` in
`app/pubspec.yaml`. App tests run on Linux in CI, so anything platform-sensitive
(fonts, contrast checks) must pass there too.

## Architecture

Two halves sharing one data model: a Flutter client with its own SQLite copy of
the shop's data, and a Laravel server that every device of a shop syncs through.

**App (`app/lib/`)** — layered:
`data/db/database_helper.dart` (sqflite; `sqflite_common_ffi` on Windows) →
`data/repositories/` → `state/` (Provider/ChangeNotifier) → `presentation/screens/`.
Pure business rules live in `domain/` (GST, pack size, FEFO batch picking,
stock, expiry status, accounting, reports) and are the main unit-test targets.
`services/` wraps the API client, auth, subscription/entitlement, notifications,
backup and imports. Layout switches by width (`AdaptiveLayout.isDesktop`, ≥ 900 px),
not by OS.

**Sync (`app/lib/sync/` ↔ `SyncController`/`SyncService`)** — every local
mutation is written to the `outbox` table; `SyncEngine` pushes in batches with
`mutation_id` (dedup) and `base_version` (optimistic concurrency), then pulls by
cursor. A conflict applies the server row immediately and keeps the local change
for "Use theirs / Keep mine". Stock is never overwritten by sync: local stock =
`server_qty_units` + unsynced `inv_movements`; movements sync separately.
Inventory works offline; **billing, purchases and returns are server operations**
(internet required) — a bill is refused (409) if any batch changed since the
device loaded it. Purchases create batches/movements on the server and devices
pull them.

**Backend (`backend/app/`)** — thin API controllers in `Http/Controllers/Api/`
(all routes in `routes/api.php` under `/api/v1`, custom Bearer tokens hashed in
`api_tokens`, no Sanctum) delegating to `Services/` (BillingService,
PurchaseService, ReturnService, SyncService, GstReportService,
ProfitReportService, PartyLedger, GroqInvoiceReader for AI invoice reading,
GooglePlayVerifier for Play Billing). Shared calculation helpers are in `Support/` (`GstMath`,
`PackSize`, `StockLedger`, `DocumentSeries` for gap-free invoice/CN/DN numbers).
The admin panel is Filament 5 (`Filament/Resources/`). Plans are bought with
Google Play Billing in the Android app only (`services/play_store.dart`,
`SubscriptionService`); the server checks every purchase with Google
(`/purchase/verify`, RTDN at `/rtdn`). Windows/Mac use the plan bought on the phone.

**Money maths must match on both sides.** `app/lib/domain/gst.dart` +
`domain/pack_size.dart` mirror `backend/app/Support/GstMath.php` +
`Support/PackSize.php`. Prices are integer paise, stored per price pack (per
strip when the pack size applies), and each line is computed as
`round(price × qty / pack)` once. `app/test/gst_math_test.dart` and
`backend/tests/Unit/GstMathTest.php` share the same test vectors — change both
together.

**Schema** — real shops are live, so no `migrate:fresh` on the server and no
editing past migrations. Backend: add a new migration that only adds columns
or tables. App: bump `_dbVersion` in `database_helper.dart`, add an
`_onUpgrade` step and the same column in `_onCreate`, and test the upgrade.
