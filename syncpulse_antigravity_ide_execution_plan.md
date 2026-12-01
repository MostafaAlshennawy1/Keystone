# SyncPulse — Offline-First Task & Productivity Manager (Flutter)

## 1. Project Overview & Objective
Build **SyncPulse**, a production-grade, **Offline-First** Flutter task management application designed with Clean Architecture. The app must allow users to create, update, complete, and delete tasks completely offline, persist them locally in SQLite, and automatically synchronize changes with a remote REST API when internet connectivity is restored.

**Important Code Quality Goal:** Write clean, idiomatic, well-commented Dart code so every architectural pattern (DI, Repository, Cubit, Interceptors, Sync Engine, Testing) is easy to read, maintain, and explain in technical interviews.

---

## 2. Tech Stack & Dependencies
Install and configure the following packages in `pubspec.yaml` (after scaffolding the Flutter project in Phase 1):

**Dependencies:**
- `flutter_bloc` & `equatable` (State Management — Cubit)
- `dio` (HTTP Client & Interceptors)
- `sqflite` & `path` (Local Relational Database; add `sqflite_common_ffi` to `dependencies` if targeting Windows/Linux desktop runtime, or keep in `dev_dependencies` for Dart VM tests)
- `flutter_secure_storage` (Encrypted Token Storage)
- `connectivity_plus` (Network Status Monitoring)
- `get_it` (Dependency Injection / Service Locator)
- `go_router` (Declarative Routing & Deep Linking)
- `uuid` (Client-side UUID v4 generation for offline-safe IDs)
- `intl` (Date formatting)

**Dev Dependencies:**
- `bloc_test`
- `mocktail`
- `sqflite_common_ffi` (SQLite support in pure Dart VM unit tests on Windows/macOS/Linux)
- `flutter_lints`

---

## 3. Architecture & Folder Structure
Use a **Feature-First Clean Architecture** layout:

```text
lib/
├── core/
│   ├── constants/
│   │   └── api_constants.dart
│   ├── di/
│   │   └── injection_container.dart       # get_it setup
│   ├── errors/
│   │   ├── exceptions.dart                # ServerException, CacheException
│   │   └── failures.dart                  # Failure hierarchy (ServerFailure, CacheFailure, NetworkFailure)
│   ├── network/
│   │   ├── dio_client.dart                # Configured Dio instance + separate refresh Dio + mock toggle
│   │   ├── auth_interceptor.dart          # QueuedInterceptor for Bearer token & 401 refresh
│   │   ├── token_storage.dart             # Core TokenStorage interface (decouples core from features/auth)
│   │   ├── mock_remote_interceptor.dart   # Stateful in-memory mock server (UUID upsert/delete/401)
│   │   └── network_info.dart              # Connectivity wrapper (isConnected + debounced onStatusChange)
│   ├── database/
│   │   └── local_database.dart            # SQLite singleton, table/index creation, migrations, FFI init
│   ├── routing/
│   │   └── app_router.dart                # go_router config with refreshListenable, deep links & auth redirect
│   ├── sync/
│   │   └── sync_service.dart              # Push/Pull engine, mutex lock, LWW & remote-delete reconciliation
│   └── theme/
│       └── app_theme.dart                 # Material 3 Light & Dark themes
├── features/
│   ├── auth/
│   │   ├── domain/
│   │   │   └── repositories/auth_repository.dart
│   │   ├── data/
│   │   │   ├── datasources/auth_local_datasource.dart   # flutter_secure_storage (implements TokenStorage)
│   │   │   └── repositories/auth_repository_impl.dart
│   │   └── presentation/
│   │       ├── cubit/
│   │       │   ├── auth_cubit.dart
│   │       │   └── auth_state.dart
│   │       └── pages/login_page.dart
│   └── tasks/
│       ├── domain/
│       │   ├── entities/task_entity.dart
│       │   └── repositories/task_repository.dart
│       ├── data/
│       │   ├── models/task_model.dart                   # toJson, fromJson, toMap, fromMap
│       │   ├── datasources/
│       │   │   ├── task_local_datasource.dart           # sqflite CRUD + pending/reconcile queries
│       │   │   └── task_remote_datasource.dart          # Dio CRUD (idempotent PUT upsert & DELETE)
│       │   └── repositories/task_repository_impl.dart   # Local-first CRUD & soft-delete (no SyncService cycle)
│       └── presentation/
│           ├── cubit/
│           │   ├── tasks_cubit.dart                     # Loads local tasks, applies TaskFilter, listens to sync events
│           │   ├── tasks_state.dart                     # Includes TaskFilter (all, active, completed, highPriority)
│           │   ├── sync_cubit.dart                      # Tracks online/offline/syncing/synced status
│           │   └── sync_state.dart
│           ├── pages/
│           │   ├── tasks_home_page.dart
│           │   └── task_detail_page.dart                # Supports deep link /tasks/:id (cold-start safe)
│           └── widgets/
│               ├── sync_status_banner.dart
│               ├── task_card.dart
│               └── task_form_bottom_sheet.dart
└── main.dart
```

---

## 4. Local SQLite Schema (`local_database.dart`)
Create a `tasks` table with the following columns and index to support full offline-first synchronization and soft deletes:

```sql
CREATE TABLE tasks (
  id TEXT PRIMARY KEY,                     -- Client-generated UUID v4
  title TEXT NOT NULL,
  description TEXT,
  priority INTEGER NOT NULL,               -- 0: Low, 1: Medium, 2: High
  due_date TEXT,                           -- ISO-8601 string
  is_completed INTEGER NOT NULL DEFAULT 0, -- 0 or 1
  is_synced INTEGER NOT NULL DEFAULT 0,    -- 0: pending sync, 1: synced
  is_deleted INTEGER NOT NULL DEFAULT 0,   -- 0: active, 1: soft-deleted pending remote delete
  updated_at TEXT NOT NULL                 -- ISO-8601 UTC timestamp for conflict resolution
);

CREATE INDEX idx_tasks_sync_state ON tasks (is_deleted, is_synced);
```

---

## 5. Core Technical Requirements

### A. Offline-First Data Flow (`TaskRepositoryImpl` & Decoupled Sync)
1. **Read (`getTasks` / `getTaskById`):** Always read active tasks (`is_deleted = 0`) immediately from `sqflite` so the UI loads instantaneously without a blocking spinner.
2. **Create (`createTask`):** Generate a `UUID v4`, set `updated_at = DateTime.now().toUtc().toIso8601String()`, set `is_synced = 0`, and persist to `sqflite` immediately.
3. **Update (`updateTask` / `toggleComplete`):** Update locally in `sqflite` with `is_synced = 0` and a fresh UTC `updated_at`.
4. **Delete (`deleteTask`):** Perform a **Soft Delete** (`is_deleted = 1, is_synced = 0`, fresh `updated_at`) locally so it disappears from UI immediately while remaining queued for remote deletion.
5. **No Circular Dependencies:** `TaskRepositoryImpl` only handles local persistence (plus optional remote-fetch helpers if needed) and does **not** inject `SyncService`. `TasksCubit` (or a sync trigger callback) invokes `SyncService.syncAll()` after local mutations when online, keeping the dependency graph strictly acyclic.

### B. Synchronization Engine (`SyncService`)
- Depend on `TaskLocalDataSource`, `TaskRemoteDataSource`, and `NetworkInfo` (not `TaskRepository`).
- **Concurrency & Connectivity Guards:**
  - Use an in-flight mutex/flag (`_isSyncing`) so overlapping calls (rapid network flaps + pull-to-refresh) coalesce cleanly instead of running duplicate sync loops.
  - Listen to `NetworkInfo.onStatusChange` (debounced) to trigger `syncAll()` when transitioning from offline to online. Note that `connectivity_plus` checks interface state rather than guaranteed internet reachability, so every network call must still handle timeouts/failures gracefully.
- **Push Phase:** Query all rows where `is_synced = 0` using `idx_tasks_sync_state`.
  - If `is_deleted == 1`: Call remote `DELETE /tasks/:id`; on success, hard-delete the row from `sqflite`.
  - Else: Call idempotent remote upsert (`PUT /tasks/:id` with client UUID); on success, update `is_synced = 1` in `sqflite`.
  - Wrap each row in `try/catch` so a single failure does not abort the rest of the queue.
- **Pull Phase:** Fetch remote tasks and merge into `sqflite`:
  - **Last-Write-Wins (LWW):** Compare UTC `updated_at` timestamps; only overwrite/insert a local row if it does not exist locally OR (`is_synced == 1` AND remote `updated_at` is strictly newer than local `updated_at`). Never overwrite unsynced local changes (`is_synced == 0`).
  - **Remote Deletion Reconciliation:** For local rows where `is_synced = 1 AND is_deleted = 0` that are no longer present in the remote snapshot (or are returned as server tombstones), delete them from `sqflite`.
- **UI Notification:** Emit a completion event on an `onSyncCompleted` stream so `TasksCubit` automatically reloads SQLite and updates `TaskCard` sync badges.

### C. Networking & Auth (`DioClient`, `AuthInterceptor`, & Mock Remote)
- Use `Dio` with `BaseOptions` (`connectTimeout: 10s`, `receiveTimeout: 10s`).
- Implement `AuthInterceptor extends QueuedInterceptor` depending only on `core/network/token_storage.dart`:
  - `onRequest`: Read access token from `TokenStorage` and attach `Authorization: Bearer <token>`.
  - `onError`: If status code is `401`, refresh the token using a **separate unauthenticated `Dio` instance** (avoiding interceptor deadlock/recursion), save the new tokens, and retry the queued request cleanly. If refresh fails, clear tokens and invoke an `onSessionExpired` callback so `AuthCubit` logs the user out.
- **Stateful Mock Remote (`useMockRemote = true` by default):**
  - Instead of relying on public fake APIs like JSONPlaceholder (which ignore client UUIDs and reject `PUT`/`DELETE` on custom IDs), attach `MockRemoteInterceptor` to `Dio` when `useMockRemote = true`.
  - The mock server maintains an in-memory task store keyed by client UUID, supports `GET /tasks`, idempotent `PUT /tasks/:id`, `DELETE /tasks/:id`, `POST /auth/refresh`, configurable latency/error injection, and a `401` expiry simulation toggle so the full `Dio` + `QueuedInterceptor` + `SyncService` pipeline works end-to-end offline/online without a private backend.

### D. Routing (`go_router`)
- `/login` -> `LoginPage` (mock auth flow storing access/refresh tokens via `AuthRepository` / `flutter_secure_storage`).
- `/` -> `TasksHomePage`.
- `/tasks/:id` -> `TaskDetailPage` (deep linkable; loads task directly by ID from `TaskRepository` so cold-start deep links work even before `TasksHomePage` mounts, and shows a clean "Task not found" state for missing/deleted IDs).
- Wire `refreshListenable` (a `ChangeNotifier` bridging `AuthCubit.stream`) into `GoRouter` alongside the `redirect` guard so login, logout, and expired-session events redirect automatically.

### E. UI / UX Specifications
- Clean **Material 3** design with Light & Dark Mode support.
- **Sync Status Banner** at the top of `TasksHomePage`:
  - Offline: Amber banner (`"Offline Mode — Changes saved locally"`).
  - Syncing: Blue subtle progress bar (`"Syncing pending changes..."`).
  - Synced: Green brief status or subtle badge.
- **Task Card:** Shows title, priority chip (Low/Med/High), due date, checkbox, and a small sync indicator icon (cloud-done if `is_synced == 1`, cloud-upload/pending if `is_synced == 0`).
- **Interactions:** Pull-to-refresh triggers `SyncService.syncAll()`, Filter chips (`All`, `Active`, `Completed`, `High Priority` tracked via `TaskFilter` in `TasksState`), FloatingActionButton opens `TaskFormBottomSheet`.
- Use `const` constructors, `ListView.builder`, and `BlocBuilder` with `buildWhen` to prevent unnecessary rebuilds.

---

## 6. Phased Execution Plan (STRICT RULES)
**Agent Instructions:**
- Execute this project strictly phase by phase. Do NOT skip phases.
- **Teaching & CV Mastery Rule:** For every phase, explain **every block of code line by line** (what each line/keyword does and why). Whenever there are multiple architectural or implementation ways to solve something, explain the alternatives, their trade-offs, and why our chosen approach is best.
- **Project Config:** Target platforms are **Android & iOS only** (`--platforms=android,ios`); package/app name is `syncpulse` (org `com.syncpulse`).
- After completing each phase, run `flutter analyze` (and `flutter test` in Phase 6), update the Phase Progress Checklist below, commit to Git, summarize what was created with line-by-line explanations, and **stop to wait for user confirmation** before proceeding to the next phase. Each phase must leave the codebase compiling with zero analyzer errors.

### Phase Progress Checklist
- [x] **Phase 1: Project Setup & Core Infrastructure**
- [ ] **Phase 2: Auth Feature & Routing**
- [ ] **Phase 3: Tasks Domain & Data Layer**
- [ ] **Phase 4: Sync Engine & Dependency Injection**
- [ ] **Phase 5: Presentation Layer (Cubits & UI)**
- [ ] **Phase 6: Automated Unit & BLoC Testing**

- **Phase 1: Project Setup & Core Infrastructure**
  - Scaffold the Flutter app (`flutter create` with explicit org/app name and target platforms), configure `pubspec.yaml` (including `sqflite_common_ffi` for desktop/VM tests), and run `flutter pub get`.
  - Create `core/errors/`, `core/constants/`, `core/database/local_database.dart` (with `idx_tasks_sync_state`), `core/network/` (`token_storage.dart`, `dio_client.dart`, `auth_interceptor.dart`, `mock_remote_interceptor.dart`, `network_info.dart`), and `core/theme/app_theme.dart`.
- **Phase 2: Auth Feature & Routing**
  - Implement `features/auth/` (`domain/repositories/auth_repository.dart`, `data/` using `flutter_secure_storage` implementing `TokenStorage`, `AuthCubit`, and `LoginPage`).
  - Implement `core/routing/app_router.dart` with `go_router`, `refreshListenable`, auth `redirect`, and lightweight placeholder widgets for `/` and `/tasks/:id` (to be replaced in Phase 5) so Phase 2 compiles and passes `flutter analyze`.
- **Phase 3: Tasks Domain & Data Layer**
  - Implement `TaskEntity`, `TaskRepository`, `TaskModel`, `TaskLocalDataSource` (`sqflite`), `TaskRemoteDataSource` (`Dio` with idempotent `PUT` upsert & `DELETE`), and `TaskRepositoryImpl` (Local-first CRUD + Soft Delete, without direct dependency on `SyncService`).
- **Phase 4: Sync Engine & Dependency Injection**
  - Implement `core/sync/sync_service.dart` (depending on data sources + `NetworkInfo`, with `_isSyncing` mutex, Push/Pull, LWW, remote-deletion reconciliation, and `onSyncCompleted` stream).
  - Wire everything cleanly in `core/di/injection_container.dart` using `get_it` (connecting `AuthInterceptor`'s `onSessionExpired` to `AuthCubit`).
- **Phase 5: Presentation Layer (Cubits & UI)**
  - Implement `TasksCubit` (with `TaskFilter` and `onSyncCompleted` listener), `SyncCubit`, `TasksHomePage`, `TaskDetailPage` (cold-start safe ID lookup), `SyncStatusBanner`, `TaskCard`, and `TaskFormBottomSheet`.
  - Replace Phase 2 placeholder routes in `app_router.dart` with the real pages and connect `main.dart` with `MultiBlocProvider` and `MaterialApp.router`.
- **Phase 6: Automated Unit & BLoC Testing**
  - Write unit and BLoC tests in `test/` using `mocktail`, `bloc_test`, and `sqflite_common_ffi` (where applicable):
    1. `task_repository_impl_test.dart` (offline create, soft delete, local read, `getTaskById`).
    2. `sync_service_test.dart` (pushing pending tasks, isolating per-row errors, hard-deleting synced soft-deletes, Pull LWW protecting `is_synced = 0`, remote-deletion reconciliation, and `_isSyncing` mutex).
    3. `auth_interceptor_test.dart` (Bearer header injection, queuing concurrent 401 requests during single token refresh + retry, refresh failure invoking `onSessionExpired`).
    4. `tasks_cubit_test.dart` & `sync_cubit_test.dart` (state transitions, filter changes, sync-completion reload).
    5. Widget test for `TaskCard` / `SyncStatusBanner` (optional bonus verification).
  - Run `flutter test` and `flutter analyze` and ensure 0 errors and 100% passing tests.
