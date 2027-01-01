# Keystone v2.2 — Master Feature & Zero-Dead-End Audit Plan

> **Designed with Neon (`gemini-neon-xhigh`)** against the live repository at commit `9553290` (SQLite `v5`, Supabase migrations `0006`–`0010` verified `8/8 PASS`, native Android `AudioTrack` engine, **8** native Android home-screen widgets, strict `module_boundary_test.dart` for Codeforces).
>
> **Scope (12 Features):**
> - **Tier 1:** `T1.2` Sound Mix & Auto-Stop · `T1.3` Evening Wrap-Up / Daily Review · `T1.4` Quick Capture (NL Parser + Android Tile + Launcher Shortcuts) · `T1.5` Focus Reflection & Task Time Actuals · **`T1.N` Notes for every Task & every Subtask**
> - **Tier 2 / Selected:** `T2.7` Recurring Habits Strip · `T2.8` Annual Activity Heatmap · `T2.9` Cosmetic Widget Accent Sync (all 8 Android widgets) · `T2.10` Pomodoro Cycles / Auto-Break Queue · `T2.11` Encrypted / Scheduled Local Auto-Backups · `T2.13` Interactive CSV / Markdown Export · `T2.15` Smart Optional Codeforces Tie-In

> **Local Triage Notes (Zero Unnecessary Dependencies):**
> - **`T1.3` Share Card:** Reuse the existing `RepaintBoundary` + `weekly_card_exporter` pattern (PNG download on Web, native `Intent.ACTION_SEND` share via existing MethodChannel on Android) — zero need for `share_plus` unless explicitly desired.
> - **`T2.11` Encryption (`PBKDF2-HMAC-SHA256` + `AES-256-GCM`):** Implement via native Android `javax.crypto` + WebCrypto (with a shared pure-Dart fallback or `cryptography` package only if approved) so the `keystone_enc_v1` envelope stays 100% interoperable between Android and Web.

---

## 1. Data Model & Migration Blueprint (Single `v5 → v6` Wave)

Do **not** trickle schema changes per feature. Ship **one** SQLite `v5 → v6` migration and **one** Supabase migration wave (`0011` + `0012`) before building UI features.

### Synced vs. 100% Local Split

| Layer | Features & Storage | Rationale |
|---|---|---|
| **SQLite v6 + Supabase Synced** | `tasks.estimated_minutes` (`T1.5`), `focus_sessions.reflection_note` & `focus_quality` (`T1.5`), `habits` & `habit_logs` (`T2.7`), `tasks.subtasks_json[].note` (`T1.N`, zero DDL) | User-authored domain data that must survive device switches and Web/Android sync. |
| **100% Local (`app_settings` / `SharedPreferences` / SAF)** | `T1.2` sound mix & volumes, `T1.3` evening review schedule & `review.last_completed_day`, `T1.4` Quick Capture parser + Android Tile/Shortcuts, `T2.8` heatmap (read-only over `daily_stats`), `T2.9` widget theme preference, `T2.10` Pomodoro cycle preset & active queue JSON, `T2.11` SAF URI + auto-backup schedule, `T2.13` export, `T2.15` CF upsolve reminder time & filter | Device-specific preferences, transient state, or pure projections. Tomorrow's Big 3 in `T1.3` writes to existing synced `daily_plan`. |

### Exact SQLite `v5 → v6` DDL (`LocalDatabase`)

1. **`tasks` (existing):**
   - `ALTER TABLE tasks ADD COLUMN estimated_minutes INTEGER;`
   - **Task notes (`T1.N`):** Reuse existing `tasks.description` (`TEXT NULL`).
   - **Subtask notes (`T1.N`):** Add optional `final String? note;` to `SubTask` in `lib/features/tasks/domain/entities/task_entity.dart`. In `SubTask.fromJson`, read `(json['note'] as String?)?.trim()` (treat empty as `null`). In `SubTask.toJson`, omit `'note'` when `null`/empty so older builds and existing JSON rows stay byte-compatible. Zero DDL required.
2. **`focus_sessions` (existing):**
   - `ALTER TABLE focus_sessions ADD COLUMN reflection_note TEXT;`
   - `ALTER TABLE focus_sessions ADD COLUMN focus_quality TEXT;` (allowed: `'deep'`, `'steady'`, `'distracted'`, or `NULL`).
   - **Rule 2 invariant:** `CompanionTableSyncService` continues filtering `status != 'running'`. Reflection fields are populated **only** when transitioning to `completed`/`abandoned` (or edited post-completion), so running blocks never sync.
3. **`habits` (new table, `T2.7`):**
   ```sql
   CREATE TABLE habits (
     id TEXT PRIMARY KEY,
     title TEXT NOT NULL,
     target_days_mask INTEGER NOT NULL DEFAULT 127,
     sort_order INTEGER NOT NULL DEFAULT 0,
     archived INTEGER NOT NULL DEFAULT 0,
     is_synced INTEGER NOT NULL DEFAULT 0,
     is_deleted INTEGER NOT NULL DEFAULT 0,
     updated_at TEXT NOT NULL
   );
   CREATE INDEX idx_habits_updated_at ON habits(updated_at);
   ```
4. **`habit_logs` (new table, `T2.7`):**
   ```sql
   CREATE TABLE habit_logs (
     id TEXT PRIMARY KEY, -- deterministic: '${habitId}:${YYYY-MM-DD}'
     habit_id TEXT NOT NULL,
     day TEXT NOT NULL,   -- 'YYYY-MM-DD' local calendar date
     completed INTEGER NOT NULL DEFAULT 1,
     is_synced INTEGER NOT NULL DEFAULT 0,
     is_deleted INTEGER NOT NULL DEFAULT 0,
     updated_at TEXT NOT NULL
   );
   CREATE INDEX idx_habit_logs_day ON habit_logs(day);
   CREATE INDEX idx_habit_logs_habit_day ON habit_logs(habit_id, day);
   ```

### Exact Supabase Migrations (`0011` & `0012`)

- **`supabase/migrations/0011_v6_schema_extensions.sql`:**
  - `ALTER TABLE public.tasks ADD COLUMN IF NOT EXISTS estimated_minutes INTEGER;`
  - `ALTER TABLE public.focus_sessions ADD COLUMN IF NOT EXISTS reflection_note TEXT, ADD COLUMN IF NOT EXISTS focus_quality TEXT CHECK (focus_quality IS NULL OR focus_quality IN ('deep', 'steady', 'distracted'));`
  - Create `public.habits` and `public.habit_logs` with `(user_id, id)` composite PK, RLS policies matching `0005` (`auth.uid() = user_id`), and `TEXT` 6-digit microsecond UTC `updated_at`.
  - **CRITICAL Trigger Rule:**
    - `public.habits`: attach **BOTH** `trg_a_enforce_habits_tombstone` (`enforce_smallint_tombstone`) AND `trg_z_enforce_habits_lww` (LWW).
    - `public.habit_logs`: attach **LWW ONLY (`trg_z_enforce_habit_logs_lww`) — NO tombstone trigger**. Just like `daily_plan` in `0010`, `habit_logs` uses reusable deterministic PKs (`habitId:YYYY-MM-DD`). Toggling done → undone → done on the same day must remain valid. Prefer toggling `completed = 0/1` (keeping `is_deleted = 0`) for unchecking, reserving `is_deleted = 1` only for parent habit cascade deletion.
- **`supabase/migrations/0012_update_delete_user_account.sql`:**
  - Update `public.delete_user_account()` (from `0006`) to also `DELETE FROM public.habit_logs WHERE user_id = v_uid;` and `DELETE FROM public.habits WHERE user_id = v_uid;` before deleting `auth.users`.

### Mandatory Lockstep Alignment Checklist for `v5 → v6`

- **Schema Downgrade Guard:** Keep `SchemaDowngradeScreen` (moving `.db` + `.db-wal` + `.db-shm` aside on Android, reload/reset prompt on Web) live before shipping `v6`.
- **ALL 8 Android Native Home Widgets (`KeystoneWidgetDataLoader.kt`):** Bump `SUPPORTED_SCHEMA_VERSION` from **`5` to `6` in the exact same commit** as the `v6` bump — otherwise all 8 widgets immediately render `"Update Keystone to view data"`. Also fix stale comment in `KeystoneWidgetUpdater.kt` (`"ALL 7"` → `"ALL 8"`).
- **Timestamp Normalization:** All new/updated rows (`habits`, `habit_logs`, `focus_sessions`, `tasks`) write `updated_at` via the single fixed 6-digit microsecond UTC helper (`YYYY-MM-DDTHH:mm:ss.SSSSSSZ`).
- **Backup & Restore (`BackupCoordinator`):** Bump backup format version (`schemaVersion: 6`) while keeping `v5` imports valid (missing cols → `null`, missing `habits`/`habit_logs` → `[]`, filter unknown columns). Never export `focus_sessions` with `status = 'running'`.
- **Core Math Isolation:** `habits` / `habit_logs` have their own consistency ring & habit streak; they **never** write to `daily_stats`, Keystone `points`, `rating`, or `streak_freezes`.

---

## 2. Phase-by-Phase Execution Order

| Phase | Scope | Why This Order |
|---|---|---|
| **Phase 0: Pre-Flight** | Verify `SchemaDowngradeScreen`, `normalizeUtcIso()` 6-digit UTC helper, replace silent `catch (_) {}` with logged error reporting (`keystone_sound_service.dart:52,60,68,88`, `KeystoneWidgetActionReceiver.kt`, `KeystoneAudioPlayer.kt`, sync/notif services). | Eliminates silent failures and timestamp bugs before adding new tables/features. |
| **Phase 1: Single Schema & Sync Wave** | SQLite `v6` + Supabase `0011`–`0012` + `KeystoneWidgetDataLoader.kt` `v6` bump + `SubTask.note` + `TaskEntity.estimatedMinutes` + `FocusSession` reflection fields + `habits`/`habit_logs` repos & `CompanionTableSyncService` + `BackupCoordinator` `v6`. | One schema bump, zero version thrashing, full sync/backup/delete coverage from day 1. |
| **Phase 2: Low-Risk / Pure-Projection Wins** | **`T1.N`** (Task & Subtask Notes UI) → **`T2.8`** (Annual Heatmap) → **`T2.13`** (CSV/Markdown Export) → **`T2.9`** (Cosmetic Widget Accent Sync across all 8 Android widgets). | Zero complex state machines; immediately validates `v6` DB + Android widget bridge. |
| **Phase 3: Focus & Audio Engine** | **`T1.2`** (Multi-layer Sound Mix + Volume + Auto-Stop) → **`T2.10`** (Pomodoro Cycles / Auto-Break Queue) → **`T1.5`** (Reflection Modal + `est_minutes` vs actuals in Weekly Insights). | `T2.10` and `T1.5` both hook into Focus block completion/pause lifecycle; `T1.2` stabilizes audio lifecycle first. |
| **Phase 4: Daily Loops & Fast Entry** | **`T2.7`** (Recurring Habits Strip) → **`T1.3`** (Daily Review / Evening Wrap-Up Flow) → **`T1.4`** (Quick Capture NL Parser + Android Quick Settings Tile + Launcher Shortcuts). | `T1.3` reads straggler tasks, daily plan, and daily stats; `T1.4` adds native Android entry points on top of stable routes. |
| **Phase 5: Power Backup & Isolated CF Module** | **`T2.11`** (Encrypted / Scheduled Local Auto-Backups via SAF) → **`T2.15`** (Smart Optional Codeforces Tie-In). | `T2.11` backs up the complete `v6` schema (including habits); `T2.15` stays strictly isolated under `lib/modules/codeforces/`. |
| **Phase 6: Dead-End Audit & Release Verification** | Run the full Section 5 audit protocol across Android + Web. | Catches orphaned UI, broken roundtrips, and boundary regressions before shipping. |

---

## 3. Architecture & Edge Cases per Feature

### `T1.2` — Focus ↔ Ambient & Sound Mix Controls
- Extend `KeystoneSoundService` and `KeystoneSoundBackend` to support up to **3 simultaneous ambient layers** (`Map<KeystoneAmbient, double>` weights `0.0..1.0`) plus master ambient volume and cue volume.
- **Android:** Single mixer or pooled max-3 `AudioTrack`s with live per-layer float gain multipliers in Kotlin (zero click/restart stutter on slider drag) + proper `AudioFocusRequest` handling (duck on nav prompts, pause on phone calls).
- **Web:** Web Audio API `AudioBufferSourceNode` (looping) → per-layer `GainNode` → master `GainNode` → `ctx.destination` (unlock `AudioContext` on first gesture).
- **Auto-Stop:** `FocusCubit` calls `soundService.stopAmbient()` on `pauseBlock()`, `finishBlock()`, `abandonBlock()`, and leaving Focus screen when `sound.auto_stop_on_pause` is `true` (default `true`).
- **Edge Cases:** Clamp combined gain (`sum <= 1.0` or soft-clip `tanh`) to prevent PCM16 clipping; replace all 4 `catch (_) {}` in `keystone_sound_service.dart`; 48dp slider thumbs and layer chips; respect RTL slider direction.

### `T1.3` — Daily Review / Evening Wrap-Up Flow
- 3-step bottom sheet/modal (`/review` route launched from Home evening banner / Settings / Evening notification):
  1. **Stragglers:** Uncompleted tasks due today or in today's `daily_plan` — 1-tap Done, Move to Tomorrow (`dueDate + 1d`), or Drop from Plan.
  2. **Tomorrow's Big 3:** Pick up to 3 tasks → writes directly to `daily_plan` for `tomorrow` (`YYYY-MM-DD:0..2`) using the existing manual-slot save path.
  3. **Today's Summary & Share Card:** Reads `daily_stats` for today (points, focus minutes, streak) + renders a `RepaintBoundary` PNG share card.
- **Edge Cases:** Logical 4am day cutoff when opened past midnight (`00:30`); skip/empty-state Step 1 if zero stragglers; fixed `textScaler: TextScaler.noScaling` only inside exported PNG canvas (on-screen UI stays clamped at `1.0..1.3`).

### `T1.4` — Quick Capture (NL Parser + Android Tile + Launcher Shortcuts)
- Pure Dart parser (`lib/features/tasks/domain/quick_capture_parser.dart`), 100% offline, zero packages:
  - Priority: `!1`/`!high` → `high`, `!2`/`!med` → `medium`, `!3`/`!low` → `low`.
  - Category: `#work`, `#study`, `#personal`, `#urgent`, `#general`.
  - Estimate: `~30m`, `~1h`, `~90m` → `estimatedMinutes` (feeds `T1.5`).
  - Dates/Times (English + Arabic): `today`/`اليوم`, `tomorrow`/`بكرة`/`غدا`, weekdays, `6pm`/`18:00` → `dueDate` + default reminder.
  - Shows live removable chips below input before Save.
- **Android:** `KeystoneQuickCaptureTileService.kt` (`TileService`, API 24+; use `startActivityAndCollapse(PendingIntent)` on API 34+!) + `res/xml/shortcuts.xml` (`Quick Capture`, `Start 25m Focus`), reusing `FLAG_ACTIVITY_SINGLE_TOP | FLAG_ACTIVITY_CLEAR_TOP`.
- **Web:** `Ctrl+K` / `N` shortcut opens the same Quick Capture modal.
- **Edge Cases:** Mixed Arabic + `!1 #study` tokenization without corrupting RTL ordering.

### `T1.5` — Focus Session Reflection & Task Time Actuals
- On `completed` (or manual abandon with `actualMinutes >= 5`): show non-blocking 1-tap reflection sheet (`Deep`, `Steady`, `Distracted` + optional 1-line `reflectionNote` max 200 chars + Skip). Updates the **already-saved** finalized `FocusSession` (`is_synced = 0`, `updated_at = normalizeUtcIso(now)`).
- Task form adds optional `Estimated minutes` (`15 / 25 / 50 / 90m` + custom).
- Weekly Insights aggregates `SUM(actual_minutes)` grouped by `task_id` (`is_deleted = 0 AND status != 'running'`) vs `tasks.estimated_minutes` (`"Est vs Actual"` ratio + top-3 variance tasks + `"Unlinked focus"` bucket).
- **Edge Cases:** Rule 2 safe — reflection never writes to `'running'` rows. Swiping away the sheet never loses the completed block.

### `T1.N` — Notes for Every Task AND Every Subtask
- **Task Notes:** Surface `TaskEntity.description` with a subtle note badge on task rows when non-empty; multiline note editor with clickable URLs.
- **Subtask Notes:** Add `note` to `SubTask`. Each subtask row gets a 48dp note icon button (filled when note exists, outline when empty) opening a compact inline editor or sheet; updates `tasks.subtasks_json`, bumps `tasks.updated_at`, sets `is_synced = 0`.
- **Edge Cases:** Length caps (2,000 chars subtask note, 10,000 chars task description); preserve unknown JSON keys on `SubTask`; auto-detect RTL text direction per paragraph.

### `T2.7` — Recurring Habits / Routines Strip
- Separate compact horizontal collapsible strip on Home showing today's scheduled habits (`(target_days_mask & (1 << (weekday - 1))) != 0 && archived == 0 && is_deleted == 0`) with 48dp circular check-off ring.
- Tap ring → deterministic `habit_logs` row `'${habitId}:${today}'`, toggles `completed` (`0 ↔ 1`), `is_synced = 0`.
- Habit Manager sheet (add/edit/archive/delete + 28-day consistency grid per habit).
- **Edge Cases:** Midnight rollover refresh; deleting a habit soft-deletes parent + logs in one transaction; **never** writes into `daily_stats`, `points`, or `rating`.

### `T2.8` — Annual Activity Heatmap
- Pure read-only view on Progress/Insights reading the last 365 days from `daily_stats` (`focus_minutes` / `points` into 5 monochrome Obsidian/Bone intensity buckets: `0`, `1–29m`, `30–59m`, `60–119m`, `120m+`) + hollow ring/dot for `froze == 1`.
- Horizontal `SingleChildScrollView` anchored to today (right in LTR / left in RTL); tap square → tooltip/card (date, minutes, tasks, points, freeze status).
- **Edge Cases:** Zeroed days render empty (never stale rating); generous nearest-cell hit-testing; pads `< 365` days of history cleanly.

### `T2.9` — Cosmetic Widget Accent Sync
- Wire existing `widget.accent` unlock + Settings picker (`Auto` / `OLED Black` / `Warm Bone`).
- Persist `widget.theme` in `app_settings` + push `widget_theme` & `widget_accent_unlocked` to Android `SharedPreferences` → `KeystoneWidgetUpdater.updateAllWidgets(context)`.
- Shared `KeystoneWidgetThemeResolver.resolve(context)` used by **ALL 8** widget providers.
- **Edge Cases:** Revert immediately when `widget.accent` rental expires; hide Android-only picker on Web.

### `T2.10` — Pomodoro Cycles / Auto-Break Queue
- Preset selector on Focus setup: `Single`, `2 × 50m + 10m`, `4 × 25m + 5m`, or custom `(cycles, focusMin, breakMin)`.
- Active queue persisted locally in `app_settings` (`focus.active_cycle_json`).
- Focus leg completes → cue + stop ambient (`T1.2`) + optional quick reflection (`T1.5`) → auto-start local break countdown (`Skip Break` / `End Cycle`) → break ends → chime + new `FocusSession` row for next leg.
- **Edge Cases:** Breaks are **never** inserted into `focus_sessions`. Kill during break → reopen checks `breakEndsAtUtc` and prompts `"Break finished — Start leg N/M"` instead of silently launching a timer.

### `T2.11` — Encrypted / Scheduled Local Auto-Backups
- **Android:** SAF (`ACTION_OPEN_DOCUMENT_TREE` + `takePersistableUriPermission`) + `WorkManager` (daily/weekly, `requiresBatteryNotLow = true`) + on-app-open catch-up; rolling last 5 files.
- **Encryption (`keystone_enc_v1`):** Optional passphrase using **PBKDF2-HMAC-SHA256** (100k+ iterations, 16B random salt) + **AES-256-GCM** (12B random IV). Key/passphrase stored strictly in `flutter_secure_storage` (Android Keystore) — never SQLite or `SharedPreferences`.
- **Restore:** Auto-detect plain JSON vs `keystone_enc_v1` → prompt passphrase → decrypt → `BackupCoordinator` safe restore.
- **Web:** Hide SAF folder picker; expose manual "Download Encrypted Backup" / "Import Encrypted Backup" with the identical envelope.
- **Edge Cases:** Gracefully handle revoked SAF permissions with re-pick banner.

### `T2.13` — Interactive CSV / Markdown Export
- Pure Dart formatter (`lib/features/export/domain/keystone_exporter.dart`) with preview, range selector (`This Week` / `Last 30 Days` / `All`), and entity toggles (Tasks+Subtasks+Notes, Focus Logs+Reflections, Habits).
- **Markdown:** Obsidian/Notion-ready with YAML frontmatter and indented subtask notes.
- **CSV:** RFC 4180 compliant + **CSV formula-injection protection** (prefix cells starting with `=`, `+`, `-`, `@` with `'`) + optional UTF-8 BOM for Arabic Excel support.

### `T2.15` — Smart Optional Codeforces Tie-In (Rule 1 & `module_boundary_test.dart` Safe)
- **100% inside `lib/modules/codeforces/`** — zero imports from outside except `app_router.dart`.
- Separate Upsolve Card + pure `filterByRatingAndTags(queue, minRating, maxRating, tags)` inside `codeforces_analytics.dart`.
- Daily upsolve reminder (`cf_upsolve_daily` ID namespace via core `NotificationService`, payload `/modules/codeforces?tab=upsolve`); cancels when disabled or empty.
- **Rule 1 wall:** Never displays Keystone rating/points; never writes to `daily_stats`, `tasks`, `focus_sessions`, or `streak_freezes`.

---

## 4. No Dead Ends — Complete Integration Matrix

| Feature | Entity / Model | SQLite (`v6`) | Sync | Supabase (`0011`–`0012`) | Backup / Restore | Delete Account | Notifications | Android Widgets (8) | Settings | UI Entry Point | Tests |
|---|---|---|---|---|---|---|---|---|---|---|---|
| **T1.2** Sound Mix | `SoundMixConfig` | `app_settings` | — (local) | — | Optional prefs | Wiped on delete | — | — | Sound Mix & Auto-Stop | Focus Audio sheet + Settings | Mix math, gain clamp, auto-stop |
| **T1.3** Daily Review | `DailyReviewState` | `app_settings` + `daily_plan` | Tomorrow Big 3 | Existing `daily_plan` | Via `daily_plan` | Covered | Evening reminder | Refreshes Big 3 & Today | Review time toggle | Home banner + Settings + Notif | 3-step flow, manual slot lock, PNG render |
| **T1.4** Quick Capture | `ParsedQuickCapture` | `tasks` | Existing `SyncService` | Existing `tasks` | Covered | Covered | Schedules due reminder | Refreshes Task/Today | Shortcut info | Home FAB/bar + Tile + Shortcuts + `Ctrl+K` | EN + AR parser, Intent route |
| **T1.5** Reflection & Actuals | `FocusSession` + `TaskEntity.estimatedMinutes` | `focus_sessions` + `tasks` cols | Existing (Rule 2 kept) | `0011` cols + CHECK | `BackupCoordinator` `v6` | Covered | — | `KeystoneWidgetDataLoader` `v6` | Reflection prompt toggle | Post-block modal + Task form + Insights | Post-finish only, Rule 2, est-vs-actual |
| **T1.N** Task & Subtask Notes | `SubTask.note` + `description` | `tasks.subtasks_json` | Existing `SyncService` | Existing `tasks` | Backward-compat JSON | Covered | — | — | — | Task badge + Subtask 48dp icon | Legacy `fromJson`, empty omission, RTL |
| **T2.7** Habits Strip | `HabitEntity`, `HabitLog` | `habits`, `habit_logs` | `CompanionTableSyncService` | `0011` (`habits` LWW+tombstone, `habit_logs` LWW only) | `BackupCoordinator` `v6` | `0012` deletes both | Optional habit reminder | `KeystoneWidgetDataLoader` `v6` | Show/hide strip | Home strip + Manage Habits sheet | Toggle roundtrip, deterministic PK, zero `daily_stats` write |
| **T2.8** Annual Heatmap | `HeatmapDayCell` | Read `daily_stats` | — | — | — | — | — | — | — | Progress / Insights | 365d bucketing, freeze marker, tap inspect |
| **T2.9** Widget Accent Sync | `WidgetThemeMode` | `app_settings` + `SharedPrefs` | `unlocks` | Existing `unlocks` | Via `unlocks` | Clears prefs | — | **ALL 8** + `ThemeResolver` | Widget Theme (Android only) | Settings + Unlocks | Resolver tests, expiry revert, Web hide |
| **T2.10** Pomodoro Cycles | `FocusCycleState` | `app_settings` | Focus legs only | — | — | Wiped | Break-end chime | Focus shows `1/4` | Default preset | Focus setup picker | Chain legs, kill-in-break, zero break rows |
| **T2.11** Encrypted Auto-Backups | `EncryptedBackupEnvelope` | `app_settings` + SecureStorage | — | — | `BackupCoordinator` `v6` | Clears key/schedule | Failure notice | — | Auto-Backup + Passphrase | Settings → Backup & Restore | AES-GCM roundtrip, wrong pwd, `v5→v6`, Web |
| **T2.13** CSV / MD Export | `ExportOptions` | Read `tasks`/`sessions`/`habits` | — | — | — | — | — | — | — | Settings → Export + Insights | RFC 4180, formula injection, MD notes |
| **T2.15** Codeforces Tie-In | `CfUpsolveFilter` | `app_settings` (`cf.*`) | — | — | — | Clears `cf.*` | `cf_upsolve_daily` | — | CF Module only | `/modules/codeforces` + Notif | `module_boundary_test`, Rule 1 isolation |

---

## 5. Post-Build Verification & Dead-End Audit Plan

Run **in order** after completing Phases 1–5. Do not ship until every gate passes with zero exceptions.

### Gate 1: Automated Static & Architecture Audits
1. `flutter test test/architecture/module_boundary_test.dart` → **0 violations**.
2. `flutter analyze --no-fatal-infos` → **0 errors, 0 warnings**.
3. **Zero silent catch audit:** grep `lib/` for `catch\s*\(_\)\s*\{\s*\}` → **0 matches** in touched/new files.
4. **Rule 1 & Rule 2 static audit:**
   - grep `lib/modules/codeforces/` for `daily_stats|points|streak_freezes|focus_sessions|tasksTable` → **0 matches**.
   - grep `lib/core/sync/` to confirm `status != 'running'` filter intact and reflections never write on `'running'` rows.
5. **Orphan column & settings audit:** cross-check every `LocalDatabase` `v6` column against `toRow()`/`fromRow()`, `CompanionTableSyncService`, `0011`/`0012` SQL, and `BackupCoordinator`. Cross-check every new `app_settings` key has both a writer and live consumer.

### Gate 2: Database, Sync & Backup Roundtrip Matrix
1. **`v5 → v6` upgrade & `v6 → v5` downgrade:** seed real `v5` DB → open `v6` → assert zero data loss, null defaults, all 8 Android widgets render `Ready` (not `NewerSchema`). Open `v7`-bumped DB on `v6` → confirm `SchemaDowngradeScreen`, `.db` + `-wal` + `-shm` move together, and `Start fresh` restores from Supabase.
2. **Two-device sync roundtrip (Android ↔ Web):** task + `estimatedMinutes` + description + subtask `note` + completed Focus `Deep` + `reflectionNote` + habit ON→OFF→ON → sync → verify identical on Web → edit on Web → sync → verify convergence with zero stuck `is_synced = 0` rows and all `updated_at` matching `^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}Z$`.
3. **Encrypted backup & Delete Account:** export `.ksbak` → test wrong passphrase (error, zero mutation) → restore correct passphrase on Web & clean Android install → assert 1:1 parity. Delete throwaway account → assert **0 rows** across all 9 synced Supabase tables (`tasks`, `focus_sessions`, `proof_events`, `daily_plan`, `unlocks`, `daily_stats`, `streak_freezes`, `habits`, `habit_logs`).

### Gate 3: Reachability & Dead-End UI Walkthrough (Android + Web)
- **Zero dead controls:** every button, Settings row, Android Quick Settings Tile, Launcher Shortcut, notification tap, and all **8** Android widgets open a live screen/action and reflect state immediately.
- **Platform parity:** Android-only controls hidden/labeled on Web; Web equivalents (`Ctrl+K`, encrypted download, WebAudio multi-layer mix) clean with zero console errors.
- **Accessibility & RTL:** largest system font scale (clamped ~`1.3x`, zero `RenderFlex overflowed`); Arabic + RTL mixed Quick Capture/notes/sliders/heatmap; all new interactive targets ≥ **`48dp`**.
- **Kill & lifecycle stress:** force-stop during (a) running Pomodoro focus leg with ambient mix, (b) active break, (c) mid-sync pull → verify clean recovery, stopped audio, intact checkpoints, and uncorrupted `daily_stats`.
