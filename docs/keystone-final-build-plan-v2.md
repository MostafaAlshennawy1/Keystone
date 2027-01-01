# Keystone: Final Build Plan (v2 — Audited & Extended with Home Screen Widgets)

> **Status:** Revised after **Neon (`gemini-neon-xhigh`)** critical review against the live codebase (`2.0.3+5`, commit `6c8e744`) + full audit of the existing Android home screen widget.
> **Original file:** `C:\Users\mosta\Downloads\keystone-final-build-plan.txt` (actually a `.docx` file with a `.txt` extension; preserved untouched).

Read this whole page before touching anything.

---

## How to Work Through This Plan

- Read the code as it is today before changing anything. The app already has: a per-user local SQLite database (`v5`), a sync engine for tasks plus six companion tables (`focus_sessions`, `proof_events`, `daily_plan`, `unlocks`, `daily_stats`, `streak_freezes`), a points and rating engine (`DailyStatsCalculator` + `ProgressRules`), a focus timer with pause, a shop with rentals, a settings screen, an optional Codeforces module, a native Android home screen widget (`KeystoneWidgetProvider`), and a GitHub Actions workflow (`build_apk.yml`) that builds a release APK and publishes a GitHub Release. **Do not rebuild any of it.**
- Do the items in the order given under **Execution Order**. Each one can be finished and checked on its own.
- Plain behaviour only: no new third-party packages unless an item explicitly names one, and no background work/foreground services that keep the app awake.
- Do not add anything that is not in this list.
- Do not touch the daily plan generation/save contract, the sync engine's push/pull contract, or the points and streak maths, except where an item explicitly says to.
- After each item, run the relevant analyzer/tests and say in one line what changed and how you checked it.

### Two Invariant Rules (Hold for Every Item — Including Widgets)

1. **Two separate ratings:** The app's own rating is always clearly labeled **Keystone Rating** (never displayed in a way that could be read as his Codeforces rating), and the Codeforces module never writes into the app's points, rating, or streak. No widget may show Codeforces data alongside Keystone rating.
2. **No running focus blocks on the server:** A focus block with `status = 'running'` (including when paused!) is never sent to the server. Only `completed` or `abandoned` ones are.

### Where It Stands Today

- App version: **`2.0.3+5`**.
- **Already fixed in repo** (verified — do **not** redo):
  - `CompanionTableSyncService` `validateStatus` already checks `status != 401` on both push (`companion_table_sync_service.dart:251-252`) and pull (`companion_table_sync_service.dart:331-332`).
  - `SyncService` already emits `_emitSyncCompleted` on partial push failure (`sync_service.dart:327-332`).
- **Five** SQL migrations exist in `supabase/migrations/` (`0006` through `0010`), **not four**.
- Release builds in `android/app/build.gradle.kts:36` still use `signingConfigs.getByName("debug")` (random ephemeral key on GitHub Actions).
- `build_apk.yml:46` currently tags releases as `v${NAME}-build.${{ github.run_number }}` (not `pubspec.yaml` build number).
- There is no crash reporting anywhere in the app.
- Only **one** Android home screen widget exists, and it still uses old SyncPulse blue-cyan gradient branding, runs SQLite `OPEN_READWRITE` on the main thread, uses `FLAG_ACTIVITY_CLEAR_TASK`, mixes completed/open tasks, truncates strings unsafely for Arabic/RTL, and only refreshes from `TasksCubit`.

---

## Part 0. Pre-Flight Backup & Database Migrations (His to Do by Hand)

### 0A. Fix `BackupCoordinator` Before Trusting the Backup _(from Blind Scan #7 — High)_

- **Why first:** Part 0 tells him to take a backup using the app's own Backup & restore screen before touching Supabase. Today:
  - `ImportMode.replace` hard-deletes rows instead of tombstoning and keeps old sync cursors.
  - `exportAllToJson` exports `'running'` focus sessions, which can break `merge` when a local block is already running.
  - `replace` does not filter unknown columns from older/newer exports.
- **Check:** Export → wipe → import (`replace` and `merge`) succeeds with zero errors, sync cursors reset on `replace`, and running sessions are never exported as merge-breaking live rows.

### 0B. Run Supabase Migrations `0006` → `0010` (Manual, One at a Time)

Run these in order in the Supabase SQL Editor on the project the app actually points at. Wait for each one to report success before running the next. If any reports an error, **stop and report it**.

1. **`0006_delete_user_account.sql`** — Creates the RPC function the Delete account button calls.
2. **`0007_task_tombstone_protection.sql`** — Enforces tombstone dominance on `tasks`, `focus_sessions`, and `proof_events`. **Excludes `daily_plan`** intentionally because `daily_plan` uses reusable deterministic primary keys (`YYYY-MM-DD:slotIndex`).
3. **`0008_focus_session_pause.sql`** — Adds the two pause columns (`paused_at`, `paused_seconds`) to `focus_sessions`. Until this runs, every focus session push fails because the server rejects unknown columns.
4. **`0009_server_lww_protection.sql`** — Server keeps the newer row when a stale push arrives.
   - **Check trigger ordering:** Verify that `trg_a_*` (from `0007`) and `trg_z_*` (from `0009`) execute cleanly together in Postgres so `0009` does **not** reject the `+1ms` bump produced by `0007`.
5. **`0010_fix_daily_plan_tombstone.sql`** — Idempotently drops any legacy `trg_a_enforce_daily_plan_tombstone` trigger on `public.daily_plan` so cleared slots can be refilled/regenerated. (Safe no-op if `0007` was run from the latest commit.)

### 0C. Post-Migration Verification (Corrected to Respect Rule 2)

Run in this order:
1. **Tombstones:** Delete a task on the phone → sync → open Web → confirm it is gone → sync again → confirm it stays gone.
2. **Daily plan slot reuse:** Clear a `daily_plan` slot → sync → refill that same slot → sync → open Web → confirm the new slot sticks.
3. **Focus session + pause columns (Rule 2 safe!):** Start a short block on the phone → **pause it** → **resume it** → **finish or abandon it** → sync → open Web → confirm the finished/abandoned block appears with its actual focused minutes (excluding paused duration) and pause columns synced cleanly. _(Do **not** expect a currently running/paused block to appear on Web — Rule 2 forbids pushing `status = 'running'`.)_
4. **Delete account:** Test on a **throwaway account only**. Never on his own account.

---

## Part 1. Core Data Safety & Sync Stability

### Item 1. One Recoverable Screen for Newer Data (`DatabaseSchemaDowngradeException`)

> _Do this before any item that adds a database column._

- **Should:** When the app catches `DatabaseSchemaDowngradeException`, show one full-screen recovery page in plain words with two actions:
  1. **Update app** — opens the GitHub releases page.
  2. **Start fresh on this device** — cleanly closes the DB, **moves all three SQLite files (`.db`, `.db-wal`, `.db-shm`) together** into a timestamped backup folder (never deleted!), creates a new empty DB, **resets all sync watermarks/cursors** (including any stored outside SQLite), and pulls from the server.
- **Web / IndexedDB branch:** There are no `.db` files to move on Web. Show a Web-specific message with **Reload / Update** (for stale Service Worker) and an optional **Export & Reset local cache** path.
- **Offline Start Fresh:** If offline, reach a clear empty-state home screen telling him data will pull when back online.
- **Check:** Build a test copy with `_databaseVersion + 1`, open once, then install the normal build over it. The single screen appears, the old `.db` + `-wal` + `-shm` are preserved in the backup folder, and **Start fresh** pulls everything back cleanly.

### Item 2. Eliminate Logout & Account-Switch Races _(from Blind Scan #2 — Critical)_

- **Should:**
  - Add `cancelAndReset()` / epoch generation guard to `CompanionTableSyncService`.
  - Check `_isStale(epoch)` inside `SyncService`'s push loop **immediately before** `markAsSyncedBatch`.
  - Add a generation/mutex guard inside `LocalDatabase` (`switchUser` / `close` / `clearCurrentUserData`).
  - Make delayed hydration waves (`250ms` / `900ms` in `main.dart`) cancellable on sign-out / account switch.
  - Reset any in-memory retry/backoff state on logout.
  - Trigger `HomeWidgetService.clearWidget()` on sign-out so **all** home screen widgets immediately clear.
- **Check:** Test signing out mid-sync and switching between two accounts rapidly — zero cross-account leaks, zero closed-DB crashes, and widgets show the signed-out state.

### Item 3. Normalize `updated_at` Timestamps & Fix Conflict Retries / LWW

> _Folds in Blind Scan #10 (High) + original Item 4._

- **Timestamp normalization first:** Ensure `normalizeUtcIso` produces a **fixed-width 6-digit microsecond UTC ISO-8601 format** (`.SSSSSSZ`) everywhere on Dart Web and Android so SQLite's ASCII string comparisons match Postgres `timestamptz` (`.123Z` must never beat `.123456Z`).
- **Retry conflicts & handle silent LWW:**
  - Do not permanently park `409` rows for the whole session. Keep a visible not-synced mark, retry with exponential backoff on subsequent cycles, and after max retries show a clear "stuck" state on the task with a manual **Retry** button.
  - Handle **both** explicit `409` responses **and** silent LWW rejections (where `0009` returns `OLD` and PostgREST replies `200/204`): fetch the server's copy and reconcile by keeping whichever is newer.
- **Allow newer remote edits on unsynced rows safely:**
  - Relax `AND tasks.is_synced = 1` in `task_local_datasource.dart:316` so a strictly newer remote edit can unblock a stuck row.
  - **Protect local tombstones:** Keep `tasks.is_deleted = 0` guard in `task_local_datasource.dart:314` so a live remote edit never resurrects a local pending delete.
- **Depends on:** Migration `0009`, `normalizeUtcIso` fix, and Item 1 (if retry metadata is stored in SQLite; otherwise keep in memory and reset on logout).
- **Check:** Edit a task offline on phone, edit the same task later on Web, sync phone → phone shows Web's version, stuck badge clears, second sync is a no-op. Add a Web-vs-Mobile microsecond tie/order unit test.

### Item 4. Rebuild `daily_stats` Only After a Complete Pull _(Revised Original Item 2)_

- **Should:** Put the incomplete-pull guard in a **shared layer** (`DailyStatsCalculator` reading a `lastPullIncomplete` flag set by `SyncService` / `CompanionTableSyncService`) — **not** only inside `SyncService` — because `UnlocksCubit._reload()` (`unlocks_cubit.dart:182`) also calls `rebuildAll()` directly!
- **Offline rule:** Block rebuild **only** when a sync pull actually started and failed/aborted (`401`, network error, partial table error). Normal offline usage (no failed pull in flight) **must** still rebuild locally so offline users earn points immediately.
- **UI state:** Keep last computed totals on screen and show a subtle `"Waiting for full sync"` note on Unlocks while `lastPullIncomplete == true`.
- **Check:** Unit test where one companion table fails to pull → calling `SyncService` **and** opening `UnlocksCubit._reload()` writes zero rows to `daily_stats` and preserves stored totals. Verify offline task completion still updates local points when no pull failed.

---

## Part 2. Focus Integrity, Progress Math & Core Reliability

### Item 5. Killed Focus Block Recovery & `FocusCubit` Hardening

> _Folds in Blind Scan #8 (High) + original Item 1._

- **Fix `FocusCubit` concurrency first:**
  - Add in-flight guards on `startBlock`, `finishBlock`, and `abandonBlock`.
  - Call `_cancelTicker()` inside `resumeBlock()` and emit `resumedSession` before calling `finishBlock()`.
- **Checkpoint writes (no background service!):**
  - While a block is running and unpaused, write elapsed `actual_minutes` into its own `focus_sessions` row once per minute **and** on `AppLifecycleState.paused` / `inactive` / `detached` (Android Doze pauses `Timer.periodic` when screen is off, so lifecycle write is mandatory).
  - Checkpoint updates **must NOT** set `is_synced = 0` (and sync pending counts must ignore `status = 'running'`), preventing fake "unsynced changes" banners and respecting Rule 2.
  - Guard checkpoint writes with session ID + running status so a late checkpoint can never overwrite an already finished/abandoned block.
- **Reconciliation on reopen (`focus_repository_impl.dart:367-381`):**
  - An unpaused block whose `plannedEndAt` passed while killed ends as `abandoned` using its **checkpointed** `actual_minutes` (clamped `0..plannedMinutes`, paused time excluded) — **never** naively computing `plannedEndAt - startedAt`, which would falsely award 50 minutes for a block killed at minute 40! Accept ≤ 60s granularity on OS force-stop.
  - A paused block never auto-expires or completes itself.
- **Check:** Start a 5 min block, wait 2 min, force-stop from Android Settings, wait past planned end, reopen → shows `abandoned` with ~2 min recorded, included in today's minutes, 0 completion bonus. Repeat with a pause in the middle → paused time excluded.

### Item 6. Zeroed Day Rating & Full-History Calculation (O(1) Gaps)

> _Original Items 5 & 6._

- **Item 6a — Zeroed day must zero `rating` too (`daily_stats_calculator.dart:185-209`):**
  - Store `'rating': 0` when zeroing dropped days.
  - Add `(prev['rating'] ?? 0) == 0` to the `alreadyZero` check so previously zeroed rows holding stale `rating: 800` get cleaned up on next rebuild.
  - Audit every consumer of `daily_stats.rating` (charts, current rating card, and the new widgets) so a zeroed day never renders a fake drop to `0`.
- **Item 6b — Remove the 365-day arithmetic cutoff (`progress_rules.dart:161-166`):**
  - Points and current rating must reflect **all** historical records regardless of age.
  - Do **not** iterate day-by-day over multi-year empty gaps: compute long empty gaps in **O(1)** (decay is capped at `15`, rating has a floor `minRating`).
  - Keep the 365-day cap **only** on materializing empty day rows in SQLite.
  - Ensure the zeroing loop (`daily_stats_calculator.dart:182`) never zeroes real activity rows older than 365 days.
- **Check:** Seed a test with a solve 400 days ago (and one 10 years ago) → points counted, rating carries correctly, O(1) execution fast, empty row count stays bounded, and removing the last row of a day produces a fully zero row including `rating = 0`.

### Item 7. Notification Timezones & Cold-Start Deep Links _(from Blind Scan #9 & #4)_

- **Notifications (`Blind Scan #9` — High):**
  - Call `tz.setLocalLocation(...)` using the device's actual timezone so reminders fire at local time instead of UTC.
  - Stop caching permission denial/exception forever in `_permissionsFuture`.
  - Replace non-deterministic `taskId.hashCode` with a stable persisted/deterministic 32-bit hash for notification IDs.
- **Deep Links & `/reset-password` (`Blind Scan #4` + partial `#6` — Critical):**
  - Sequence `handleInitialLink()` cleanly relative to `checkAuthStatus()` so `pendingErrorMessage` is never dropped and Web/deep-link target URLs aren't wiped during `AuthInitial`.
  - Ensure `AppRouter` does not kick `AuthLoading`/`AuthError` off `/reset-password`.
- **Check:** Schedule a task reminder and confirm it fires at the right local hour; deny then grant notification permission in Settings and confirm rescheduling works; cold-start from a password reset link and confirm it lands on `/reset-password`.

---

## Part 3. Honest Shop, Touch Targets & Large Text

### Item 8. Honest Shop on Android (Step 1 Only for `v2.1.0`)

> _Step 2 (real native Android WAV/ambient audio player + Audio Focus handling) is **explicitly deferred to `v2.1.1`** so no new audio plugin destabilizes this release._

- **Should:**
  - Because `unlocks` syncs between Web and Android, **do NOT silently hide** the 4 gated sound packs on Android (if a user bought/rented one on Web, hiding it makes spent points disappear).
  - Instead, show them with a clear **`Web only`** badge, disable `Rent` / `Own` buttons on Android, and disable fake `SystemSoundType.click` previews on Android.
  - If a Web-selected pack cannot play on Android, show a one-time notice instead of playing silence or pretending with a system click.
  - Web audio stays unchanged.
- **Check:** Android shop never sells or previews silent/fake packs; a pack unlocked on Web still shows as owned with a `Web only` badge on Android.

### Item 9. Touch Targets (44–48dp)

- **Should:** Meet **48×48dp** on Android (≥ 44pt iOS equivalent) without shifting visual layout: move outer padding inside `InkWell`/`GestureDetector` or use `MaterialTapTargetSize.padded`.
  - Home task checkbox
  - Daily plan slot done box
  - Focus screen close button
  - `DIM` and `GRAIN` chips on Focus screen
  - Subtask `promote` and `delete` buttons (verify adjacent hit boxes don't overlap!)
  - Clear buttons in task form
- **Check:** One-handed taps work first time on every control above, and visual spacing matches before.

### Item 10. Large Text Resilience

- **Should:** Clamp system text scaling near the top of the app using `MediaQuery.textScalerOf(context).clamp(minScaleFactor: 1.0, maxScaleFactor: 1.3)`.
- Fix layouts in this order:
  1. Home screen (task rows, plan rows, streak/points/rating trio, weekly card)
  2. Focus screen top bar + countdown digits (`FittedBox(fit: BoxFit.scaleDown)`)
  3. Unlocks shop rows (`Wrap` buttons cleanly on narrow 360dp screens)
  4. Settings list & bottom sheets
- **Check:** Set Android font size to Largest → walk every screen + sheets → zero clipping, zero yellow/black overflow bars.

---

## Part 4. Android Home Screen Widgets Overhaul & Multi-Shape Suite

> **Zero new third-party packages.** Pure native Android `AppWidgetProvider` + `RemoteViews` + existing `MethodChannel('keystone/home_widget')`. Follows **Rule 1** (Keystone Rating explicitly labeled, zero Codeforces mixing), **Rule 2** (no background polling/foreground services), and **Item 1** (safe against newer schema versions).

### Item 11. Fix the Existing Widget Infrastructure & Visual Identity

**Real bugs found in the current code (must fix first):**

| Bug | File / Location | Fix |
|---|---|---|
| Opens SQLite `OPEN_READWRITE` with `busy_timeout = 5000` on **main thread** → ANR risk + can hold locks on DB downgrade rename | `KeystoneWidgetProvider.kt:99-105` | Extract shared `KeystoneWidgetDataLoader.kt`; run inside `goAsync()` + background `Executor`; verify `PRAGMA user_version <= 5` before querying; never mutate schema |
| Tapping widget uses `FLAG_ACTIVITY_CLEAR_TASK` + `requestCode = 0` → **destroys running Focus blocks** & collides across widgets | `KeystoneWidgetProvider.kt:73-82` | Use `FLAG_ACTIVITY_SINGLE_TOP \| FLAG_ACTIVITY_CLEAR_TOP`, unique `requestCode` per widget/action, and pass `keystone_widget_route` extra to `MainActivity` → `AppRouter` |
| Query mixes completed + open tasks; formats UTC `due_date.substring(5, 10)` ignoring local timezone; uses ASCII `[x]`/`[ ]` & `.take(36)` (breaks Arabic graphemes/RTL) | `KeystoneWidgetProvider.kt:119-135` | Filter open tasks cleanly (`is_deleted = 0 AND is_completed = 0`), format due date in **local timezone**, use real `RemoteViews` rows with `maxLines="1"`, `ellipsize="end"`, `textDirection="anyRtl"`, `layoutDirection="locale"` |
| Old **SyncPulse** blue-cyan gradient (`#1D4ED8 → #0891B2`) | `widget_bg.xml` | Replace with real Keystone palette matching `app_theme.dart`: **Dark** (`#0D0D0E` bg, `#141416` surface, `#222225` border, `#F2EFE9` text, `#8E8C88` muted, `#6EE7B7` ok, `#FBBF24` high, `#F87171` overdue) + **Light** (`values` / `values-night`: `#F6F3EE` bg, `#FFFFFF` surface, `#E5E0D6` border, `#171614` text, `#6E6A63` muted) |
| Dart only calls `updateWidget()` from `TasksCubit` (`tasks_cubit.dart:70`) | `home_widget_service.dart` | Trigger debounced (300–500ms) `updateWidget()` also from `DailyPlanCubit`, `FocusCubit`, `DailyStatsCalculator`/`UnlocksCubit`, `DayRolloverController`, and `SyncService` / `CompanionTableSyncService` after pull completes |
| No midnight/timezone/update refresh | `keystone_widget_info.xml` | Register `ACTION_DATE_CHANGED`, `ACTION_TIMEZONE_CHANGED`, `ACTION_TIME_SET`, `ACTION_MY_PACKAGE_REPLACED` so Today/Big-3/Streak update cleanly at midnight |
| Generic `catch (e)` wipes widget on transient lock | `KeystoneWidgetProvider.kt:142-144` | Distinct states: Signed out · Missing DB · Newer schema (`Update Keystone`) · Empty (`All clear`) · Transient lock (keep previous frame / log safely without leaking data) |

**Shared native helper architecture (`android/app/src/main/kotlin/com/mostafaalshennawy/keystone/widgets/`):**
- `KeystoneWidgetDataLoader.kt` — single read-only-safe snapshot loader for `tasks`, `daily_plan`, `daily_stats`, `focus_sessions`.
- `KeystoneWidgetUpdater.kt` — broadcasts updates to **every** registered widget provider at once (including clearing **all** widgets on sign-out!).
- `KeystoneWidgetActionReceiver.kt` — handles interactive taps (check off task, toggle daily plan slot) inside `goAsync()`:
  - Verifies active `databaseName` matches pref (no cross-account write).
  - Verifies `PRAGMA user_version <= 5`.
  - Writes exact app-compatible UTC ISO timestamps (`normalizeUtcIso` 6-digit microseconds) + `is_synced = 0`.
  - **Never** writes directly to `daily_stats` (keeps `DailyStatsCalculator` sole writer).
  - Immediately refreshes all widgets.
- `MainActivity.kt` — reads `keystone_widget_route` intent extra (`/` · `/focus` · `/tasks/new` · `/unlocks`) on cold start and `onNewIntent` and hands it safely to Flutter routing without clearing the activity stack.

### Item 12. New Home Screen Widget Suite (6 Distinct Shapes & Layouts)

All widgets support Dark/Light (`values-night`), Android 12+ rounded corners (`clipToOutline="true"`), `previewLayout`, RTL Arabic layout, clear picker labels/descriptions in `strings.xml`, and `48dp` minimum tap areas on interactive buttons.

| # | Widget Name | Grid Size / Shape | Data Source | Layout & Interactive Features |
|---|---|---|---|---|
| 1 | **Keystone Tasks** _(upgraded existing)_ | `4×2`–`4×4` resizable card | `tasks` (`is_deleted = 0 AND is_completed = 0`) | Header with open count + `[+]` quick-add button; up to 5 real rows (priority dot, tappable check-off circle, RTL-safe title, local due pill). Tap row → open app `/` |
| 2 | **Daily Big 3** _(new)_ | `4×2` horizontal card | `daily_plan` (`day = today AND is_deleted = 0 ORDER BY slot_index`) | Shows `01 / 02 / 03` focus slots, carried-over indicator dot, `X / 3` completion pill, tappable done toggle per slot via `KeystoneWidgetActionReceiver` |
| 3 | **Keystone Pulse** _(new — compact stat)_ | `2×1` slim pill | `daily_stats` + `focus_sessions` | Ultra-minimal Obsidian pill: Streak count (`🔥 12`) + today's focus minutes (`42m`). Tap → `/unlocks` |
| 4 | **Score & Rating Card** _(new — square)_ | `2×2` rounded square | `daily_stats` | Circular progress ring (drawn cleanly to `Bitmap` in Kotlin for today's 50m goal), streak, today's minutes, **Keystone Rating** (explicitly labeled `"Keystone"` — **Rule 1!**), and tier name. **Zero Codeforces data** |
| 5 | **Quick Focus Launcher** _(new — square/circle)_ | `2×2` rounded square | `focus_sessions` (`status = 'running'`) | Tactile `Start Focus · 50m` button + quick preset chips (`25` / `50` / `90`). If a local block is active, shows static `"Active"` or `"Paused"` badge (**no ticking timer / zero battery drain!**). Tap → `/focus` |
| 6 | **7-Day Consistency Strip** _(new — slim bar)_ | `4×1` horizontal bar | `daily_stats` (last 7 local days) | 7 visual day dots/bars: worked (`#F2EFE9` filled), freeze used (`#6EE7B7` outline), missed (subtle hollow `#26262A`), day initials + streak count. Tap → `/unlocks` |
| 7 | **Quick Actions Dock** _(new — pill dock)_ | `4×1` sleek pill bar | `tasks` count | Three equal `48dp+` targets: `[+ Task]` (`/tasks/new`) · `[Focus]` (`/focus`) · `[Big 3]` (`/`), plus subtle open-count dot |

_(Deferred optional stretch for `v2.1.1`: a tall `4×3` **Combined Today Dashboard** merging Big 3 + top 2 tasks + 7-day strip, and an in-app Widget Preview/Theme picker in Settings.)_

- **Check (Widgets):**
  1. Place all 7 widgets on Android launcher in both **Dark** and **Light** modes (and with Arabic/RTL task titles).
  2. Check off a task from **Keystone Tasks** and a slot from **Daily Big 3** → persists in SQLite with `is_synced = 0` and updates inside the app immediately.
  3. Start a Focus block → tap any widget → opens app **without** killing the running Focus timer.
  4. Sign out → **all 7** widgets clear immediately to signed-out state (zero leftover user data).
  5. Test with a newer-schema DB → widgets show `"Update Keystone"` instead of crashing or opening RW locks.
  6. Verify **Rule 1**: Score & Rating Card says `"Keystone"` clearly with zero Codeforces numbers.

---

## Part 5. Release Infrastructure First, Then Version Bump

> **Critical order fix:** Original Item 11 (signing key + Crashlytics) **must** happen **before** Original Item 10 (version bump & release tag).

### Item 13. Real Signing Key, Testers & Crashlytics _(Revised Original Item 11)_

**His decisions first:**
- Tester list (individual emails or a Google Group).
- Keep the real release keystore (`.jks`) + passwords backed up encrypted **outside** the repo forever (losing it makes updating existing users impossible).
- Firebase Crashlytics (free plan) for crash reports + App Distribution for testers.

**His console steps:**
1. Create Firebase project (free tier).
2. Register Android app using `com.mostafaalshennawy.keystone` (exact `applicationId` from `build.gradle.kts:23`).
3. Download `google-services.json` and add it to `android/app/` (keep sensitive keys properly handled).
4. Create release keystore locally and add `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` to GitHub Actions Secrets.
5. Enable Crashlytics & create the tester group in Firebase App Distribution.

**Coding tool wiring:**
- Wire `signingConfigs.create("release")` in `android/app/build.gradle.kts:32-38` (reading secrets in CI, fallback-safe locally only for debug builds).
- Wire Firebase Crashlytics initialization before `runApp(...)` and verify `ndkVersion = "30.0.16248370"` compatibility on `ubuntu-latest`.
- **Upload symbols in CI:** Build with `--split-debug-info=build/symbols` and upload Flutter symbols + ProGuard mapping (`firebase crashlytics:symbols:upload`) so crash reports include readable Dart line numbers (not obfuscated garbage).
- Optionally add automatic Firebase App Distribution upload step to `build_apk.yml`.
- **Smoke test:** Add a temporary debug-only crash trigger (remove before release!), install, tap, and verify the crash arrives in Firebase Console with app version, device model, and readable stack trace.

### Item 14. Version Bump `2.1.0+6` & Tag Fix _(Revised Original Item 10)_

- **Should:**
  - Bump `pubspec.yaml` from `2.0.3+5` to **`2.1.0+6`**.
  - **Fix `build_apk.yml:46` tag collision:** Choose **one** clean policy:
    - **Recommended:** Publish releases on `push: tags: ['v*']` using `v2.1.0+6` (or `v2.1.0-build.6` matching `pubspec.yaml` build number), and keep `workflow_dispatch` for test builds.
    - _Alternative:_ Keep `github.run_number` and clearly document it in README.
  - Update `README.md` What's New section and download link to `2.1.0`.
- **One-time reinstall note (important!):** Because all previous builds were signed with throwaway debug keys, **this first build signed with the new release keystore requires a one-time uninstall** of the old debug-signed APK. From `2.1.0+6` → `2.1.1+7` onward, updates install smoothly over the previous build without losing local data.
- **Check:** Verify `2.1.0+6` installs cleanly, then build a dummy `2.1.0+7` (same keystore) and confirm it installs **over** `2.1.0+6` without uninstalling or losing local data.

---

## What Must Not Break

- **The daily plan:** Three slots, at most two carried over, a manual slot never overwritten, and the save path that writes the day's plan.
- **The sync engine:** Push then pull, tombstones for deletes, watermark for delta pulls, and **Rule 2** (running/paused focus blocks are never pushed).
- **Points & streak maths:** 1 point per completed task (max 5/day), 1 per block, 3 for 5 hours of focus, 80% rule for completed block, 1 freeze per ISO week, missed-day decay capped at 15, and the rating floor.
- **The two ratings (Rule 1):** Keystone's own rating and Codeforces rating never share a screen/widget and never feed each other.
- **Backup & restore, sign out, delete account, and all home widgets:** All must still work cleanly after migrations `0006`–`0010`.

---

## Execution Order

1. **Part 0:** Item 0A (`BackupCoordinator` fix) → Item 0B (Supabase migrations `0006`–`0010` by hand) → Item 0C (verification steps, Rule-2-safe).
2. **Data & Sync Stability:** Item 1 (Downgrade screen + `.db/-wal/-shm` + Web branch) → Item 2 (Logout/account-switch races) → Item 3 (`normalizeUtcIso` + `409`/silent LWW retry) → Item 4 (Central `rebuildAll` gate in `DailyStatsCalculator`).
3. **Focus, Math & Reliability:** Item 5 (Checkpoints + `FocusCubit` guards) → Item 6 (Zero `rating` + O(1) history gaps) → Item 7 (Notification TZ + cold-start deep links + `/reset-password`).
4. **App UX Polish:** Item 8 (Honest Shop — `Web only` badges) → Item 9 (48dp touch targets) → Item 10 (`TextScaler.clamp(1.0, 1.3)`).
5. **Home Screen Widgets:** Item 11 (Widget architecture, bugs, Keystone dark/light theme, Dart hooks, safe actions) → Item 12 (New multi-shape widget suite — 6 new widgets + upgraded Tasks).
6. **Release Infrastructure & Versioning:** **Item 13 FIRST** (Keystore + CI Secrets + Crashlytics + symbols + crash test) → **Item 14 LAST** (`2.1.0+6` + `build_apk.yml` tag fix + README + upgrade-over-install test).

---

## Who Does What

- **Alone, in the Supabase console:** Part 0B & 0C (`0006`–`0010` + verification).
- **Alone, in Firebase console & locally:** Release keystore creation/encrypted backup, GitHub Secrets setup, Firebase project/app registration, tester group.
- **The coding tool:** Item 0A, Items 1–12 (including the full Android widget overhaul & 7-widget suite), Item 13 code/CI wiring, and Item 14 version/tag/README updates.
