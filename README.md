# SyncPulse ⚡

**SyncPulse** is a modern, high-performance, offline-first task management application built with **Flutter**, **Clean Architecture**, and a custom **Liquid Glass** Material 3 design system.

Designed for seamless productivity, SyncPulse operates instantly without a network connection by persisting data locally in SQLite, automatically synchronizing with remote backends (Supabase or built-in Stateful Mock Server) using an incremental push/pull strategy with conflict resolution.

---

## 🌟 Key Features

* **Offline-First Synchronization Engine**: 
  - Instant local operations (create, edit, complete, delete) written directly to SQLite.
  - Background debounced synchronization queue (`SyncService`) with Last-Write-Wins (LWW) conflict resolution and batch operations.
  - Automatic connectivity monitoring for automatic recovery on reconnect.
* **Dual Backend Support**:
  - **Supabase**: Real-time cloud sync with PostgreSQL & GoTrue authentication.
  - **Stateful Mock Server**: Zero-dependency offline testing/demo interceptor using `MockRemoteInterceptor`.
* **Liquid Glass Aesthetic**:
  - Custom glassmorphism design system featuring ambient orb gradients, specular highlights, and adaptive dark/light themes.
* **Task Productivity Suite**:
  - **KPI Progress Hero**: Visual progress ring tracking daily accomplishment percentage.
  - **Weekly Pulse Insights**: Weekly completion streak counter and bar graphs (memoized for zero scroll jank).
  - **Calendar Agenda View**: Interactive 14-day date strip with unscheduled & day-specific task filtering.
  - **Task Categorization & Recurrence**: General, Work, Personal, Shopping, Health, and Study categories with daily/weekly recurrence options.
  - **Subtask Checklists**: Detailed subtasks with interactive progress indicators.
* **Security & Authentication**:
  - Secure token storage (`FlutterSecureStorage`).
  - Deep-link support (`syncpulse://auth/callback`) for OAuth and email verification flows.
* **High-Performance Engineering**:
  - Locked 60/120 FPS target with zero scroll jank.
  - `RepaintBoundary` card isolation and non-blocking `ValueNotifier` UI state scoping.
  - Background isolate parsing (`Isolate.run()`) for JSON backup import/export.

---

## 🏗️ Architecture & Project Structure

SyncPulse strictly adheres to **Clean Architecture** principles and the **BLoC/Cubit** state management pattern, keeping business logic, data persistence, and UI presentation completely decoupled.

```
lib/
├── core/                        # Infrastructure, shared services, and utilities
│   ├── constants/               # API endpoints, timeouts, and storage keys
│   ├── database/                # SQLite database helper & schema definitions
│   ├── di/                      # Dependency injection (GetIt service locator)
│   ├── errors/                  # Core failures and exceptions
│   ├── network/                 # Dio client, AuthInterceptor, MockRemoteInterceptor
│   ├── routing/                 # App navigation (GoRouter)
│   ├── services/                # Backup, HomeWidget, Notification, AuthDeepLink services
│   ├── sync/                    # Offline synchronization engine (`SyncService`)
│   └── theme/                   # Liquid Glass design system & theme management
│
└── features/                    # Modular feature layers
    ├── auth/                    # Authentication feature
    │   ├── data/                # Datasources (local & remote) and repository implementation
    │   ├── domain/              # Entities and repository interfaces
    │   └── presentation/        # AuthCubit, Login, and Splash views
    │
    └── tasks/                   # Core Task Management feature
        ├── data/                # TaskModel, SQLite/REST datasources, TaskRepositoryImpl
        ├── domain/              # TaskEntity, SubTask, TaskCategory, TaskPriority
        └── presentation/        # TasksCubit, SyncCubit, TasksHomePage, TaskDetailPage, Widgets
```

### Data Flow Overview

```
┌────────────────────────────────────────────────────────┐
│                    Presentation Layer                   │
│   (TasksHomePage, TaskCard, WeeklyInsights, Cubits)   │
└───────────────────────────┬────────────────────────────┘
                            │ Calls Usecases / Repositories
                            ▼
┌────────────────────────────────────────────────────────┐
│                      Domain Layer                      │
│        (TaskEntity, TaskRepository Interface)          │
└───────────────────────────▲────────────────────────────┘
                            │ Implemented by
┌───────────────────────────┴────────────────────────────┘
│                       Data Layer                       │
│    (TaskRepositoryImpl, LocalDatasource, SyncService)  │
└─────────────┬────────────────────────────┬─────────────┘
              │ Direct SQL Writes          │ Debounced Sync
              ▼                            ▼
┌──────────────────────────┐  ┌──────────────────────────┐
│ SQLite (Local Database)  │  │   Supabase / Mock REST   │
└──────────────────────────┘  └──────────────────────────┘
```

---

## ⚡ Performance Optimizations

1. **Eliminated Off-Screen GPU Layers (`saveLayer`)**: Removed all top-level `Opacity` and `AnimatedOpacity` wrappers from scrollable list items in favor of direct color alpha channels (`.withValues(alpha: ...)`), drastically reducing raster thread times.
2. **BackdropFilter Scoping**: Restricted heavy GPU `BackdropFilter` blurs strictly to static modal sheets and background elements, disabling them on items scrolling within lists.
3. **Isolated UI State Rebuilds**: Replaced full-page `setState` calls on search/filter changes with scoped `ValueNotifier` and `ValueListenableBuilder` widgets.
4. **Memoized Computations**: Heavy analytics scans (Weekly Insights & 14-day Calendar Agenda calculations) are memoized and recomputed only when underlying task collections mutate.
5. **Off-Main-Thread Processing**: Export/import operations for JSON backups execute off the main UI isolate via `Isolate.run()`.
6. **SQLite Indexing & Batching**: Database tables feature composite indexes for pending state, due dates, and completion status, utilizing transactional SQL batches (`txn.batch()`) for bulk mutations.

---

## 🚀 Getting Started

### 📱 Direct Download (Release APK)
You can directly download and install the latest built release APK:
- [📥 Download Latest Release APK](releases/app-release.apk)

### Prerequisites

* [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.24.0`)
* [Dart SDK](https://dart.dev/get-dart) (`>= 3.5.0`)

### Installation

1. **Clone the repository**:
   ```bash
   git clone https://github.com/MostafaAlshennawy1/SyncPulse.git
   cd SyncPulse
   ```

2. **Install dependencies**:
   ```bash
   flutter pub get
   ```

3. **Run the app**:
   - **With Stateful Mock Server** (Default, no backend setup required):
     ```bash
     flutter run
     ```
   - **With Supabase Backend**:
     ```bash
     flutter run --dart-define=SUPABASE_URL=YOUR_SUPABASE_URL --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
     ```

---

## 🧪 Testing

Run the full suite of unit, repository, datasource, and widget tests:

```bash
flutter test
```

To run static analysis:

```bash
flutter analyze
```

