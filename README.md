# Keystone

*(Formerly SyncPulse)*

An offline-first task & focus app built with **Flutter**, **Clean Architecture**, and a flat **Carbon · Bone · Ember** design system. Keystone runs on **Android** and **Web**, persists data locally in **SQLite** (WASM/IndexedDB on web), syncs automatically with **Supabase**, and is designed to be **extended cleanly through isolated optional modules**.

🌐 **Live Web App:** [keystone-focus.vercel.app](https://keystone-focus.vercel.app)  
📦 **Releases (Android APK):** [GitHub Releases](https://github.com/MostafaAlshennawy1/Keystone/releases)

---

## 📸 Screenshots

| Home (Light) | Home (Dark) | Calendar Agenda | Task Details |
| :---: | :---: | :---: | :---: |
| <img width="220" alt="Home Light" src="https://github.com/user-attachments/assets/d489ae91-3bd2-4d07-a455-0c0f725dbff9" /> | <img width="220" alt="Home Dark" src="https://github.com/user-attachments/assets/aea00530-b58a-40c5-a3f1-4205ee523947" /> | <img width="220" alt="Calendar Agenda" src="https://github.com/user-attachments/assets/9c6493cc-be4a-49b4-9310-90229e6a372b" /> | <img width="220" alt="Task Details" src="https://github.com/user-attachments/assets/330c103e-9b26-4a3c-b2c5-b6479e93ff2f" /> |

---

## ✨ What's New in v2.0.0

- **Flat Carbon · Bone · Ember UI** — Zero gradients and zero heavy blurs in core screens (`#0D0D0E` dark / `#F6F3EE` light, `#E05A2B` ember accents), crisp hairline dividers (`#1E1E21`), mono priority codes (`P1`/`P2`/`P3`), balanced hover states, and clean typography.
- **Minimal Home Dashboard** — Single-scroll layout with `FOCUSED TODAY` hero ring, `Start block 1 · 50m` primary action, 3-slot `PLAN` (`01` / `02` / `03`), hairline `TASKS` list, quiet `STREAK · POINTS · RATING` trio, and collapsible **`WEEKLY REVIEW`** card.
- **Full-Bleed Landscape Focus Screen (`/focus`)**
  - Split tabular `MM : SS` countdown, `RepaintBoundary`-isolated `CustomPainter` backdrops, automatic landscape lock, **`wakelock_plus`** (keeps Android screen awake), and `shortEdges` edge-to-edge display cutout support.
  - **17 Original Themes** (zero trademarks, zero raster assets):
    - *Signature (5):* `Pomodoro` (centered pixel tomato), `Cyberpunk` (scanlines + skyline), `Vice` (banded sun + horizon), `Norse` (interlaced vertical pillars + ember base), `Eighties` (perspective grid floor).
    - *Games (4):* `Citadel`, `Hollow`, `Aperture Lab`, `Golden Dune`.
    - *Retro (4):* `Amber CRT`, `Star Arcade`, `Pocket LCD`, `Cassette Deck`.
    - *Calm (4):* `Midnight Rain`, `Washi Ink`, `Northern Mist`, `Candlelight`.
- **Progress Engine & Unlocks Board (`/unlocks`)**
  - Pure deterministic `ProgressRules` engine: daily points (`1 pt/task`, capped at `5/day`; `1 pt/block`; `+3` bonus for 5h/day), streak with **1 automatic ISO-week freeze**, and rating starting at `800` (`Newbie` → `Grandmaster`).
  - Dual unlock paths: free permanent **Rank unlocks** and **Points Shop** (`Rent` for 7 days or `Own` permanently).
- **3-Slot Daily Plan** — Deterministic `PlanGenerator` that caps daily slots at 3, carries over up to 2 unfinished items, and never overwrites `manual` or `assistant` slots.
- **Offline-First Sync v4 & Backup v3** — Upgraded SQLite schema to **v4** (`focus_sessions`, `proof_events`, `daily_plan`, `daily_stats`, `streak_freezes`, `unlocks`, `cf_problems`, `cf_submissions`) with a generic LWW `SyncedRowEngine`, quiet `SyncStatusBanner` (hidden when synced), and **Backup v3** (`merge`/`replace`, backward-compatible with v2).
- **Onboarding & Optional Modules** — 3-card skippable onboarding (`/onboarding`) and an **Optional Modules** sheet inside `⋮` Settings (off by default).
- **Codeforces Module (Optional)** — Public API client working natively on Android and via a Supabase CORS Edge Function (`codeforces-proxy`) on Web. Accepts any handle, derives an **Upsolve Queue** (tap any problem to open it on Codeforces), **Weak Tag Mastery**, and upcoming contests.

---

## 🧩 Extensible Module Architecture

Keystone is intentionally split into a **lean, domain-neutral core** (`lib/core/`, `lib/features/`) and **isolated optional modules** (`lib/modules/<name>/`):

- **Zero Core Coupling:** Nothing under `lib/core/` or `lib/features/` may import an optional module. Only `lib/core/routing/app_router.dart` acts as the composition root to register optional routes.
- **Enforced by Automated Test:** `test/architecture/module_boundary_test.dart` scans `lib/` on every `flutter test` run and fails immediately if any module boundary is broken.
- **Off by Default:** Users enable/disable modules from **Account & Settings (`⋮`) → Optional Modules**, persisted per user in `app_settings`.
- **Add a New Module:**
  1. Create your feature cleanly under `lib/modules/<your_module>/` (`data/`, `domain/`, `presentation/`).
  2. Persist its toggle key in `app_settings` (e.g. `module.<name>.enabled`).
  3. Register its route exclusively in `lib/core/routing/app_router.dart` and surface it from `OptionalModulesSheet`.

---

## 📥 Download (Android)

Download the latest **`app-release.apk`** directly from [GitHub Releases](https://github.com/MostafaAlshennawy1/Keystone/releases) (`v2.0.0+2`).

---

## 🚀 Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.24.0`, tested on `3.50.2`)
- [Dart SDK](https://dart.dev/get-dart) (`>= 3.10.1`)

### Run Locally

```bash
git clone https://github.com/MostafaAlshennawy1/Keystone.git
cd Keystone
flutter pub get
flutter run
```

Override Supabase config at build/run time if needed:

```bash
flutter run \
  --dart-define=SUPABASE_URL=YOUR_SUPABASE_URL \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

### Build for Web (Vercel)

`vercel.json` and `vercel-build.sh` include SPA rewrites for `go_router`, WASM headers for `sqflite_common_ffi_web`, and immutable asset caching:

```bash
flutter build web --release --no-source-maps --no-wasm-dry-run
```

### Optional Supabase Setup

- **Web Codeforces CORS proxy:** Deploy `supabase/functions/codeforces-proxy/index.ts` (with `Verify JWT` turned **OFF**).
- **Optional `problem_key` column:** Run `supabase/migrations/0004_codeforces.sql` in SQL Editor.
- **Auth redirects:** Add your production URL and `keystone://auth/callback` under **Authentication → URL Configuration → Redirect URLs**.

---

## 🏗️ Project Structure

```text
lib/
├── core/
│   ├── constants/     # API endpoints, timeouts, storage keys
│   ├── database/      # SQLite v4 (native IO & Web WASM/IndexedDB)
│   ├── di/            # GetIt service locator
│   ├── errors/        # Failures and exceptions
│   ├── network/       # Dio client, AuthInterceptor, MockRemoteInterceptor
│   ├── routing/       # GoRouter navigation & composition root
│   ├── services/      # Focus notifications, backups v3, deep links, home widget
│   ├── sync/          # SyncService (tasks) & SyncedRowEngine (LWW v4 tables)
│   ├── theme/         # Carbon/Bone/Ember design system & ThemeCubit
│   ├── time/          # Injectable Clock (SystemClock / FixedClock)
│   └── widgets/       # KeystoneLogo
├── features/
│   ├── assistant/     # Assistant token hashing repository (deferred deployment)
│   ├── auth/          # Authentication (data / domain / presentation)
│   ├── focus/         # FocusSession, FocusCubit, FocusScreenPage, 17-theme registry
│   ├── onboarding/    # 3-card skippable onboarding
│   ├── plan/          # 3-slot PlanGenerator & DailyPlanRepository
│   ├── progress/      # ProgressRules & DailyStatsCalculator
│   ├── settings/      # OptionalModulesSheet
│   ├── tasks/         # Tasks CRUD, Home dashboard, hairline TaskCard, Weekly Review
│   └── unlocks/       # Rank unlocks & Points Shop
└── modules/
    └── codeforces/    # Isolated optional module (API, analytics, UI)
```

---

## 🧪 Testing & Analysis

```bash
flutter analyze
flutter test
```

All **131+** unit, widget, and architecture boundary tests (`test/architecture/module_boundary_test.dart`) pass with **0 errors and 0 warnings**.
