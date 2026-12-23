# Keystone

*(Formerly SyncPulse)*

A fast, offline-first task management app built with **Flutter**, **Clean Architecture**, and a custom **Liquid Glass** Material 3 design system. Keystone runs on **Android** and **Web**, persists data locally in SQLite (IndexedDB/WASM on web), and syncs automatically with **Supabase** when back online.

🌐 **Live Web App:** [keystone-focus.vercel.app](https://keystone-focus.vercel.app)

---

## 📸 Screenshots

| Home (Light) | Home (Dark) | Calendar Agenda | Task Details |
| :---: | :---: | :---: | :---: |
| <img width="220" alt="Home Light" src="https://github.com/user-attachments/assets/d489ae91-3bd2-4d07-a455-0c0f725dbff9" /> | <img width="220" alt="Home Dark" src="https://github.com/user-attachments/assets/aea00530-b58a-40c5-a3f1-4205ee523947" /> | <img width="220" alt="Calendar Agenda" src="https://github.com/user-attachments/assets/9c6493cc-be4a-49b4-9310-90229e6a372b" /> | <img width="220" alt="Task Details" src="https://github.com/user-attachments/assets/330c103e-9b26-4a3c-b2c5-b6479e93ff2f" /> |

---

## ✨ Features

- **Offline-First Sync Engine** — Instant local CRUD backed by SQLite with a debounced background sync queue (`SyncService`), Last-Write-Wins conflict resolution, and automatic recovery on reconnect.
- **Liquid Glass UI** — Minimalist Material 3 interface with adaptive **Light**, **Dark**, and **System** themes, ambient gradients, and smooth 60/120 FPS scrolling.
- **Progress & Insights**
  - **KPI Progress Ring** showing daily completion rate, active/overdue counts, and pending sync status.
  - **Weekly Pulse Insights** with completion streaks and a 7-day productivity chart.
- **Calendar Agenda View** — Interactive 14-day date strip to filter day-specific and unscheduled tasks.
- **Structured Tasks** — Priorities, categories (*General, Work, Personal, Shopping, Health, Study*), recurring schedules, and interactive subtask checklists.
- **Reminders, Widget & Backups** — Local notifications on mobile, Android home-screen widget, and JSON backup import/export.
- **Dual Backend Support** — Connects to **Supabase** (PostgreSQL + GoTrue Auth) in production, or falls back to an in-memory `MockRemoteInterceptor` for zero-setup debugging.

---

## 📥 Download (Android)

- **[Download Latest Release APK](releases/app-release.apk)**

Install the APK on your Android device, sign in, and start organizing your tasks immediately.

---

## 🚀 Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.24.0`)
- [Dart SDK](https://dart.dev/get-dart) (`>= 3.5.0`)

### Run Locally

```bash
git clone https://github.com/MostafaAlshennawy1/Keystone.git
cd Keystone
flutter pub get
flutter run
```

To override the default Supabase configuration at build/run time:

```bash
flutter run \
  --dart-define=SUPABASE_URL=YOUR_SUPABASE_URL \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

### Build for Web & Deploy on Vercel

The repository includes `vercel.json` and `vercel-build.sh` with SPA rewrites for `go_router` and WASM headers for `sqflite_common_ffi_web`:

```bash
flutter build web --release
```

When deploying to Vercel, add your production URL to **Supabase Dashboard → Authentication → URL Configuration → Redirect URLs** so email verification links redirect back to the web app.

---

## 🏗️ Architecture

SyncPulse follows **Clean Architecture** with **BLoC/Cubit** state management and **GetIt** dependency injection:

```text
lib/
├── core/
│   ├── constants/     # API endpoints, timeouts, storage keys
│   ├── database/      # SQLite helper (native IO & Web WASM/IndexedDB)
│   ├── di/            # GetIt service locator
│   ├── errors/        # Failures and exceptions
│   ├── network/       # Dio client, AuthInterceptor, MockRemoteInterceptor
│   ├── routing/       # GoRouter navigation
│   ├── services/      # Notifications, deep links, backups, home widget
│   ├── sync/          # Offline synchronization engine (SyncService)
│   └── theme/         # Liquid Glass design system & ThemeCubit
└── features/
    ├── auth/          # Authentication (data / domain / presentation)
    └── tasks/         # Task management (data / domain / presentation)
```

---

## 🧪 Testing & Analysis

```bash
flutter test
flutter analyze
```
