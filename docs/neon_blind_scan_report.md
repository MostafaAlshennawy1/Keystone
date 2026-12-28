# Neon Blind Deep Scan & Cross-Check vs `keystone_fix_report.md`

Independent blind scan executed by **Neon (`gemini-neon-xhigh`)** across 3 chunks (`main`, `DI`, `LocalDatabase`, `AppRouter`, `AuthInterceptor`, `AuthDeepLinkService`, `SyncService`, `CompanionTableSyncService`, `NotificationService`, `BackupCoordinator`, `DailyStatsCalculator`, `FocusCubit`, `DailyPlanSection`, `TaskLocalDataSource`), then cross-checked against `docs/keystone_fix_report.md`.

---

## 1. Confirmed Fixed (Held Up Under Blind Scan)
- **Item 4 (`auth_interceptor.dart`):** Refresh vs retry `try/catch` split is clean; only `400/401/403` on refresh ends the session. *(Note: bypassed by `CompanionTableSyncService`'s `validateStatus < 500` below.)*
- **Items 12, 51 & 56 (`daily_stats_calculator.dart`):** Diff-only upserts, single `txn.batch().commit(noResult: true)`, zeroing dropped days. *(Minor: 4 source reads run outside the write transaction; zeroed days keep stale `rating`.)*
- **Item 13 (`companion_table_sync_service.dart`):** `expectedVersions` guard on `markSyncedBatch` works for `hasSyncFlag` tables.
- **Item 18 (`daily_stats_calculator.dart`):** Strictly queries `completed_at IS NOT NULL`.
- **Item 29 (`daily_stats_calculator.dart`, `focus_cubit.dart`):** Credits sessions to `ended_at ?? started_at`.
- **Items 32 & 45 (`daily_plan_section.dart`):** `onCreateTask` forwarded to `PlanSlotPickerSheet`; header reads `X of 3 filled`.

---

## 2. Critical & High Bugs Found (New or Contested)

### CRITICAL
1. **`CompanionTableSyncService` bypasses 401 token refresh** (`companion_table_sync_service.dart:233, 310`): `validateStatus: (s) => s != null && s < 500` treats `401` as a normal response, breaking all 8 companion tables every ~1h on JWT expiry instead of triggering `AuthInterceptor` refresh.
2. **Unsynchronized logout / account-switch races** (`companion_table_sync_service.dart:50-86`, `local_database.dart:55-88, 471-492`, `main.dart:109-127`, `sync_service.dart:217-275`): No `cancelAndReset()`/epoch guard on `CompanionTableSyncService`; missing `_isStale(epoch)` inside `SyncService`'s push loop before `markAsSyncedBatch`; no mutex/generation token in `LocalDatabase`; uncancellable 250ms/900ms delayed hydration waves in `main.dart`.
3. **Permanent 409 sync deadlock & tombstone overwrite** (`task_local_datasource.dart:288-318`, `sync_service.dart:250-254`): Parking `409` leaves `is_synced = 0`, blocking newer remote rows (`AND tasks.is_synced = 1`); remote tombstone `WHERE` ignores `is_synced` and `updated_at`.
4. **Cold-start deep-link vs `checkAuthStatus()` & error-drop race** (`main.dart:47-68, 149`, `auth_deep_link_service.dart:125-190`): `handleInitialLink()` runs post-frame in parallel with both `checkAuthStatus()` and reading `pendingErrorMessage`.

### HIGH
5. **`SyncService` skips `_emitSyncCompleted` on partial push failure** (`sync_service.dart:303-327`): Pulled remote updates/tombstones don't refresh UI if any push fails.
6. **`AppRouter` issues** (`app_router.dart:294, 316-331, 412-467`): `/focus` receives a static `UnlocksCubit` snapshot (stale during 900ms Wave 2 or after purchasing); cold-start `AuthInitial` wipes Web/deep-link target URLs; catch-all `else -> /login` kicks `AuthLoading`/`AuthError` off `/reset-password`; onboarding flashes `/` before DB flag loads.
7. **`BackupCoordinator` hazards** (`backup_coordinator.dart:156, 278-289, 340-450`): `ImportMode.replace` keeps old sync cursors and hard-deletes rows instead of tombstoning; `exportAllToJson` exports `'running'` focus sessions which crash `merge` if a local session is running; `replace` doesn't filter unknown columns.
8. **`FocusCubit` concurrency & timer leak** (`focus_cubit.dart:200-322, 376-456`): Missing in-flight guards on `startBlock`/`finishBlock`/`abandonBlock`; `resumeBlock()` doesn't call `_cancelTicker()` and calls `finishBlock()` before emitting `resumedSession`.
9. **`NotificationService` UTC timezone & cached permission denial** (`notification_service.dart:96-97, 114, 130, 383-395`): Missing `tz.setLocalLocation(...)`; `_permissionsFuture` caches denial/exception forever; `taskId.hashCode` is not guaranteed stable across restarts.
10. **Web vs Mobile `updated_at` string comparison** (`task_local_datasource.dart:187, 303, 317`): `.123Z` vs `.123000Z` ASCII order unless `normalizeUtcIso` enforces fixed width.

---

## 3. Recommended Top 5 Fix Order
1. Change `validateStatus` in `CompanionTableSyncService` (`status != 401 && status < 500`).
2. Sequence `handleInitialLink()` before `checkAuthStatus()` + `pendingErrorMessage`, strip Web `#fragment`, fix `AppRouter._redirect` for `AuthLoading`/`AuthError` and preserved initial URLs.
3. Add `cancelAndReset()` + epoch guard to `CompanionTableSyncService`, `_isStale(epoch)` inside `SyncService` push loop, mutex/generation guard in `LocalDatabase`, and cancel delayed hydration timers in `main.dart`.
4. Fix `reconcileRemoteTasks` 409 deadlock + tombstone LWW, clear `_permanentlyFailedVersions` on reset, and always emit `SyncCompletionEvent` when rows changed.
5. Add in-flight guards + `_cancelTicker()` in `FocusCubit`, reactive `UnlocksCubit` in `/focus`, and `tz.setLocalLocation` + retryable permissions in `NotificationService`.
