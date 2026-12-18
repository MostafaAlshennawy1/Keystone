# ط¯ظ„ظٹظ„ ط§ظ„ظ‡ظ†ط¯ط³ط© ط§ظ„ظ…ط¹ظ…ط§ط±ظٹط© ط§ظ„ط´ط§ظ…ظ„: طھط·ظˆظٹط± SyncPulse ظˆط±ط¨ط·ظ‡ ط¨ظ€ Supabase

## 1. ظ†ط¸ط±ط© ط¹ط§ظ…ط© ط¹ظ„ظ‰ ط§ظ„طھط·ظˆط± ط§ظ„ظ…ط¹ظ…ط§ط±ظٹ (Architecture Overview)

ظپظٹ ط§ظ„ظ†ط³ط®ط© ط§ظ„ط£ظˆظ„ظ‰ ظ…ظ† **SyncPulse**طŒ ظƒط§ظ† ط§ظ„طھط·ط¨ظٹظ‚ ظ…ط¨ظ†ظٹ ط¹ظ„ظ‰ ظ…ط¹ظ…ط§ط±ظٹط© **Offline-First** ظƒط§ظ…ظ„ط© طھط¹طھظ…ط¯ ط¹ظ„ظ‰ SQLite ظ…ط­ظ„ظٹظ‹ط§ (`LocalDatabase`) ظ…ط¹ ط³ظٹط±ظپط± ظˆظ‡ظ…ظٹ ظ…ط­ظ„ظٹ (`MockRemoteInterceptor`) ظ„ظ…ط­ط§ظƒط§ط© ط§ظ„ظ…ط²ط§ظ…ظ†ط©. ظپظٹ ط§ظ„طھط±ظ‚ظٹط© ط§ظ„ط¬ط¯ظٹط¯ط©طŒ ظ†ظ‚ظ„ظ†ط§ ط§ظ„طھط·ط¨ظٹظ‚ ظ…ظ† ظ…ط¬ط±ط¯ Prototype ط¥ظ„ظ‰ طھط·ط¨ظٹظ‚ ط¥ظ†طھط§ط¬ظٹ ظٹظˆظ…ظٹ ظ…طھظƒط§ظ…ظ„ ط¨ط¯ظˆظ† ظƒط³ط± ط£ظٹ ط·ط¨ظ‚ط© ظ…ظ† ط·ط¨ظ‚ط§طھ ط§ظ„ظ€ Clean Architecture ظˆظ„ط§ ط§ظ„ظ€ 66 ط§ط®طھط¨ط§ط± (Tests) ط§ظ„ظ…ظˆط¬ظˆط¯ظٹظ† ط¨ط§ظ„ظپط¹ظ„.

ط§ظ„طھط·ظˆط± ط­طµظ„ ط¹ظ„ظ‰ 3 ظ…ط­ط§ظˆط± ظ…طھظˆط§ط²ظٹط©:
1. **طھظˆط³ظٹط¹ ظ†ظ…ظˆط°ط¬ ط§ظ„ط¨ظٹط§ظ†ط§طھ ط§ظ„ظ…ط­ظ„ظٹ (SQLite v1 â†’ v2):** ط¥ط¶ط§ظپط© ط¯ط¹ظ… ظ„ظ„ظ…ظ‡ط§ظ… ط§ظ„ظپط±ط¹ظٹط© (Subtasks)طŒ ط§ظ„طھطµظ†ظٹظپط§طھ (Categories)طŒ ط§ظ„طھظƒط±ط§ط± ط§ظ„طھظ„ظ‚ط§ط¦ظٹ (Recurrence)طŒ ط§ظ„طھظ†ط¨ظٹظ‡ط§طھ (Reminders)طŒ ظˆظ‚طھ ط§ظ„ط¥ظƒظ…ط§ظ„ ط§ظ„ط¯ظ‚ظٹظ‚ (`completed_at`)طŒ ظˆط¬ط¯ظˆظ„ ط¥ط¹ط¯ط§ط¯ط§طھ ظ…ط­ظ„ظٹ (`app_settings`).
2. **ط¯ط¹ظ… Backend ط­ظ‚ظٹظ‚ظٹ ط¹ط¨ط± Supabase:** ط±ط¨ط· ط·ط¨ظ‚ط© ط§ظ„ط´ط¨ظƒط© (`Dio`) ظ…ط¨ط§ط´ط±ط© ظ…ط¹ **GoTrue Auth** ظˆ**PostgREST**طŒ ظ…ط¹ طھط¨ط¯ظٹظ„ طھظ„ظ‚ط§ط¦ظٹ (Zero-Config Fallback) ظ„ظ€ `MockRemoteInterceptor` ظ„ظˆ ظ…طھط؛ظٹط±ط§طھ ط§ظ„ط¨ظٹط¦ط© ط؛ظٹط± ظ…ط¶ط¨ظˆط·ط©.
3. **ط¥ط¶ط§ظپط§طھ ط§ظ„ط¥ظ†طھط§ط¬ظٹط© ظˆطھط¬ط±ط¨ط© ط§ظ„ظ…ط³طھط®ط¯ظ… (Liquid Glass UX):** ط´ط±ظٹط· طھظ‚ظˆظٹظ… ظ„ظ…ط¯ط© 14 ظٹظˆظ…طŒ ط¥ط­طµط§ط¦ظٹط§طھ ط£ط³ط¨ظˆط¹ظٹط© ظ…ط¹ StreakطŒ طھظ†ط¨ظٹظ‡ط§طھ ظ…ط­ظ„ظٹط© ظ…ط¬ط¯ظˆظ„ط©طŒ طھط¨ط¯ظٹظ„ ط§ظ„ط«ظٹظ… ظ„ط­ط¸ظٹظ‹ط§طŒ ظˆطھطµط¯ظٹط±/ط§ط³طھظٹط±ط§ط¯ JSON.

## 2. ط¥ط²ط§ظٹ ط¨ظٹط´طھط؛ظ„ ط§ظ„ظ€ Supabase ط¨ط§ظ„طھظپطµظٹظ„ (ظ…ظ† ط§ظ„طµظپط±)

### ط£طµظ„ ط§ظ„ظ…ظˆط¶ظˆط¹: ط§ظ„ظپط±ظ‚ ط¨ظٹظ† Mock Server ظˆSupabase ط§ظ„ط­ظ‚ظٹظ‚ظٹ
ظپظٹ ظˆط¶ط¹ ط§ظ„ظ€ MockطŒ ط£ظٹ Request ط®ط§ط±ط¬ ظ…ظ† `Dio` ط¨ظٹطھط¹طھط±ط¶ ط¬ظˆظ‡ ط§ظ„ظ€ Interceptor ظˆظٹطھط®ط²ظ† ظپظٹ ظ…ظ„ظپ JSON ظ…ط­ظ„ظٹ ط¹ظ„ظ‰ ط§ظ„ط¬ظ‡ط§ط². ط£ظ…ط§ **Supabase** ظپط¨ظٹظ‚ط¯ظ… 4 ظ…ظƒظˆظ†ط§طھ ط­ظ‚ظٹظ‚ظٹط© ط¬ط§ظ‡ط²ط© ظ„ظ„ط¥ظ†طھط§ط¬ ظپظˆظ‚ ظ‚ط§ط¹ط¯ط© ط¨ظٹط§ظ†ط§طھ **PostgreSQL**:
* **PostgreSQL:** ظ‚ط§ط¹ط¯ط© ط§ظ„ط¨ظٹط§ظ†ط§طھ ط§ظ„ط£ط³ط§ط³ظٹط© ط§ظ„ظ„ظٹ ط¨طھط®ط²ظ† ط¬ط¯ظˆظ„ `public.tasks` ط¨ط¯ط¹ظ… ظƒط§ظ…ظ„ ظ„ظ€ `UUID` ظˆ`JSONB` ظˆ`TIMESTAMPTZ`.
* **GoTrue Auth (`/auth/v1/*`):** ط®ط¯ظ…ط© ط§ظ„ظ…طµط§ط¯ظ‚ط© ط§ظ„ظ…ط³ط¤ظˆظ„ط© ط¹ظ† ط¥ظ†ط´ط§ط، ط§ظ„ط­ط³ط§ط¨ط§طھ (`Sign Up`) ظˆطھط³ط¬ظٹظ„ ط§ظ„ط¯ط®ظˆظ„ (`Sign In`) ظˆط¥طµط¯ط§ط± **JWT Access Token** ظˆ**Refresh Token**.
* **PostgREST (`/rest/v1/*`):** ط·ط¨ظ‚ط© ط¨طھط­ظˆظ„ ط¬ط¯ط§ظˆظ„ PostgreSQL طھظ„ظ‚ط§ط¦ظٹظ‹ط§ ط¥ظ„ظ‰ REST API ظƒط§ظ…ظ„ ط¨ط¯ظˆظ† ظ…ط§ طھظƒطھط¨ ط³ط·ط± Backend ظˆط§ط­ط¯ (ظ…ط«ظ„ط§ظ‹ `GET /rest/v1/tasks?select=*`).
* **Row Level Security (RLS):** ط§ظ„ط­ظ…ط§ظٹط© ط§ظ„ظپط¹ظ„ظٹط© ط¹ظ„ظ‰ ظ…ط³طھظˆظ‰ ظƒظ„ طµظپ ظپظٹ ظ‚ط§ط¹ط¯ط© ط§ظ„ط¨ظٹط§ظ†ط§طھ ط¨ط­ظٹط« ظ…ظپظٹط´ ظ…ط³طھط®ط¯ظ… ظٹظ‚ط¯ط± ظٹظ‚ط±ط£ ط£ظˆ ظٹط¹ط¯ظ„ ط£ظˆ ظٹظ…ط³ط­ ط¨ظٹط§ظ†ط§طھ ظ…ط³طھط®ط¯ظ… طھط§ظ†ظٹ ط­طھظ‰ ظ„ظˆ ظ…ط¹ط§ظ‡ ط§ظ„ظ€ `anon key`.

### ظ„ظٹظ‡ ط§ط³طھط®ط¯ظ…ظ†ط§ `Dio` ظ…ط¨ط§ط´ط±ط© ظ…ط¹ REST ط¨ط¯ظ„ Supabase Flutter SDKطں
ط§ط³طھط®ط¯ط§ظ… `Dio` ظ…ط¨ط§ط´ط±ط© ظƒط§ظ† ظ‚ط±ط§ط± ظ‡ظ†ط¯ط³ظٹ ظ…ظ‚طµظˆط¯ ظ„ظ€ 4 ط£ط³ط¨ط§ط¨ ط¹ظ…ظ„ظٹط©:
1. **ط§ظ„ط­ظپط§ط¸ ط¹ظ„ظ‰ ط®ط· ط§ظ„ط£ظ†ط§ط¨ظٹط¨ ط§ظ„ط­ط§ظ„ظٹ (`AuthInterceptor`):** ط§ظ„طھط·ط¨ظٹظ‚ ط¨ط§ظ„ظپط¹ظ„ ظپظٹظ‡ `AuthInterceptor` ظˆ`QueuedInterceptor` ط¨ظٹط¹ط§ظ„ط¬ظˆط§ ط§ظ„ظ€ `401 Unauthorized` ظˆظٹط¹ظ…ظ„ظˆط§ Refresh ظ„ظ„ظ€ Token طھظ„ظ‚ط§ط¦ظٹظ‹ط§ ط¨ط¯ظˆظ† طھظƒط±ط§ط± ط§ظ„ط·ظ„ط¨ط§طھ. ط§ط³طھط®ط¯ط§ظ… SDK طھظ‚ظٹظ„ ظƒط§ظ† ظ‡ظٹط¯ط®ظ„ظ†ط§ ظپظٹ ط·ط¨ظ‚طھظٹظ† ظ…طµط§ط¯ظ‚ط© ظ…طھط¹ط§ط±ط¶طھظٹظ†.
2. **ط§ظ„طھط¨ط¯ظٹظ„ ط§ظ„ظپظˆط±ظٹ ط¹ط¨ط± `--dart-define`:** ظپظٹ `ApiConstants`:
   ```dart
   static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
   static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
   static bool get useSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
   static bool get useMockRemote => !useSupabase;
   ```
   ظ„ظˆ ط´ط؛ظ„طھ ط§ظ„طھط·ط¨ظٹظ‚ ط¹ط§ط¯ظٹ (`flutter run`)طŒ ط§ظ„طھط·ط¨ظٹظ‚ ط¨ظٹط´طھط؛ظ„ ط¹ظ„ظ‰ `MockRemoteInterceptor` ظپظˆط±ظ‹ط§ ظ„ظ„طھط·ظˆظٹط± ظˆط§ظ„ظ€ Unit Tests. ظˆظ„ظˆ ظ…ط±ط±طھ ظ…ظپط§طھظٹط­ SupabaseطŒ `DioClient` ط¨ظٹظˆظ‚ظپ ط§ظ„ظ€ Mock ظˆظٹظˆط¬ظ‡ ط§ظ„ط·ظ„ط¨ط§طھ ظ„ظ€ Supabase طھظ„ظ‚ط§ط¦ظٹظ‹ط§.
3. **ط­ط¬ظ… ط£طµط؛ط± ظˆط§ط¹طھظ…ط§ط¯ظٹط§طھ ط£ظ‚ظ„:** ط¨ط¯ظˆظ† ط³ط­ط¨ ط­ط²ظ… Realtime / WebSockets / Storage ط؛ظٹط± ظ…ط·ظ„ظˆط¨ط© ط­ط§ظ„ظٹظ‹ط§.
4. **ط¹ظ‚ط¯ ط¨ظٹط§ظ†ط§طھ ظˆط§ط­ط¯:** `TaskRemoteDataSourceImpl` ظˆ`AuthRepositoryImpl` ط¨ظٹط´طھط؛ظ„ظˆط§ ط¨ظ†ظپط³ ط§ظ„ظˆط§ط¬ظ‡ط© (`Abstract Repository`) ظپظٹ ط§ظ„ط­ط§ظ„طھظٹظ†.

### ط´ط±ط­ `supabase_schema.sql` ظˆط§ظ„ظ€ RLS ط³ط·ط± ط¨ط³ط·ط±
ط§ظ„ظƒظˆط¯ ط§ظ„ظ„ظٹ ط¨طھظ„ط²ظ‚ظ‡ ظپظٹ **Supabase SQL Editor** ط¨ظٹط¹ظ…ظ„ ط§ظ„ط¬ط¯ظˆظ„ ظˆط§ظ„ظپظ‡ط±ط³ ظˆط³ظٹط§ط³ط§طھ ط§ظ„ط£ظ…ط§ظ† ظƒط§ظ„طھط§ظ„ظٹ:

```sql
create table if not exists public.tasks (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  title text not null,
  description text,
  priority integer not null default 1 check (priority between 0 and 2),
  category text not null default 'general',
  recurrence integer not null default 0 check (recurrence between 0 and 3),
  subtasks jsonb not null default '[]'::jsonb,
  reminder_minutes integer,
  due_date timestamptz,
  completed_at timestamptz,
  is_completed boolean not null default false,
  is_deleted boolean not null default false,
  updated_at timestamptz not null default now()
);
```
* **`id uuid primary key`:** ظ†ظپط³ ط§ظ„ظ€ UUID v4 ط§ظ„ظ„ظٹ ط¨ظٹطھظˆظ„ط¯ ط£ظˆظپظ„ط§ظٹظ† ط¹ظ„ظ‰ ط§ظ„ظ…ظˆط¨ط§ظٹظ„طŒ ظˆط¯ظ‡ ط³ط± ظ†ط¬ط§ط­ ط§ظ„ظ€ Offline-First ط¨ط¯ظˆظ† طھط¶ط§ط±ط¨ ظپظٹ ط§ظ„ط£ط±ظ‚ط§ظ… ط§ظ„طھط³ظ„ط³ظ„ظٹط©.
* **`user_id uuid ... references auth.users(id) on delete cascade default auth.uid()`:** ط¨ظٹط±ط¨ط· ظƒظ„ ظ…ظ‡ظ…ط© ط¨ط§ظ„ظ…ط³طھط®ط¯ظ… طµط§ط­ط¨ ط§ظ„ظ€ JWT ط§ظ„ط­ط§ظ„ظٹ. ظ„ظˆ ط§ظ„ظ…ط³طھط®ط¯ظ… ط§طھظ…ط³ط­ ظ…ظ† ظ†ط¸ط§ظ… ط§ظ„ظ…طµط§ط¯ظ‚ط©طŒ ظƒظ„ ظ…ظ‡ط§ظ…ظ‡ ط¨طھطھظ…ط³ط­ طھظ„ظ‚ط§ط¦ظٹظ‹ط§ (`on delete cascade`).
* **`subtasks jsonb`:** طھط®ط²ظٹظ† ط§ظ„ظ…ظ‡ط§ظ… ط§ظ„ظپط±ط¹ظٹط© ظƒظ€ JSON ط«ظ†ط§ط¦ظٹ ط³ط±ظٹط¹ ظ‚ط§ط¨ظ„ ظ„ظ„ط§ط³طھط¹ظ„ط§ظ… ط¯ط§ط®ظ„ Postgres.
* **`check (priority between 0 and 2)` ظˆ`check (recurrence between 0 and 3)`:** ط­ظ…ط§ظٹط© ط¹ظ„ظ‰ ظ…ط³طھظˆظ‰ ظ‚ط§ط¹ط¯ط© ط§ظ„ط¨ظٹط§ظ†ط§طھ طھظ…ظ†ط¹ ط¥ط¯ط®ط§ظ„ ظ‚ظٹظ… ط؛ظٹط± طµط§ظ„ط­ط©.
* **`create index idx_tasks_user_updated on public.tasks (user_id, updated_at desc)`:** ط¨ظٹط³ط±ظ‘ط¹ ط¬ط¯ظ‹ط§ ط§ط³طھط¹ظ„ط§ظ… ط³ط­ط¨ ظ…ظ‡ط§ظ… ط§ظ„ظ…ط³طھط®ط¯ظ… ظ…ط±طھط¨ط© ط¨ط¢ط®ط± طھط¹ط¯ظٹظ„.

ط¨ط¹ط¯ظ‡ط§ ط¨ظ†ظپط¹ظ‘ظ„ **Row Level Security**:
```sql
alter table public.tasks enable row level security;

create policy "Users select own tasks" on public.tasks for select using (auth.uid() = user_id);
create policy "Users insert own tasks" on public.tasks for insert with check (auth.uid() = user_id);
create policy "Users update own tasks" on public.tasks for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "Users delete own tasks" on public.tasks for delete using (auth.uid() = user_id);
```
ط§ظ„ظ€ `auth.uid()` ط¯ط§ظ„ط© ط¯ط§ط®ظ„ظٹط© ظپظٹ Supabase ط¨طھط³طھط®ط±ط¬ ط§ظ„ظ€ `sub` (ظ…ط¹ط±ظپ ط§ظ„ظ…ط³طھط®ط¯ظ…) ظ…ظ† ط§ظ„ظ€ **JWT** ط§ظ„ظ…ط¨ط¹ظˆطھ ظپظٹ Header `Authorization: Bearer <token>`. ط¨ط§ظ„طھط§ظ„ظٹ ط­طھظ‰ ظ„ظˆ ط­ط¯ ط¹ط±ظپ ط§ظ„ظ€ `SUPABASE_ANON_KEY` (ظˆظ‡ظˆ ظ…ظپطھط§ط­ ط¹ط§ظ… ط¨ط·ط¨ظٹط¹طھظ‡)طŒ ظ…ط³طھط­ظٹظ„ ظٹظ‚ط±ط£ ط£ظˆ ظٹظƒطھط¨ طµظپ ظˆط§ط­ط¯ ظ…ط´ ط¨طھط§ط¹ظ‡ ظ„ط£ظ† Postgres ظ†ظپط³ظ‡ ط¨ظٹط±ظپط¶ ط§ظ„ط¹ظ…ظ„ظٹط©.

### ط±ط­ظ„ط© ط§ظ„ظ€ Token ظˆط§ظ„ظ…ط²ط§ظ…ظ†ط© ط®ط·ظˆط© ط¨ط®ط·ظˆط©
1. **Sign Up / Sign In:**
   * ط§ظ„ط¯ط®ظˆظ„ ط¨ظٹط¨ط¹طھ `POST /auth/v1/token?grant_type=password` ظ…ط¹ Header `apikey: <SUPABASE_ANON_KEY>`.
   * ط¥ظ†ط´ط§ط، ط§ظ„ط­ط³ط§ط¨ ط¨ظٹط¨ط¹طھ `POST /auth/v1/signup`. ظ„ظˆ طھظپط¹ظٹظ„ ط§ظ„ط¨ط±ظٹط¯ ط§ظ„ط¥ظ„ظƒطھط±ظˆظ†ظٹ (Email Confirmation) ط´ط؛ط§ظ„ ظپظٹ SupabaseطŒ ط§ظ„ط³ظٹط±ظپط± ط¨ظٹط±ط¬ط¹ `access_token: null` ظپظ€ `AuthCubit` ط¨ظٹط¹ط±ط¶ ط±ط³ط§ظ„ط© ظˆط§ط¶ط­ط© ظ„ظ„ظ…ط³طھط®ط¯ظ… ظٹط£ظƒط¯ ط¥ظٹظ…ظٹظ„ظ‡ ط§ظ„ط£ظˆظ„.
   * ط¹ظ†ط¯ ظ†ط¬ط§ط­ ط§ظ„ط¯ط®ظˆظ„طŒ ط¨ظ†ط­ظپط¸ `access_token` ظˆ`refresh_token` ظˆ`user.email` ظˆ`user.id` ظپظٹ `FlutterSecureStorage`.
2. **ط­ظ‚ظ† ط§ظ„ظ€ Headers ظپظٹ `AuthInterceptor`:**
   * ط£ظٹ ط·ظ„ط¨ ط±ط§ظٹط­ ظ„ظ€ `/auth/*` ط¨ظٹطھط¨ط¹طھ ظ…ط¹ط§ظ‡ `apikey` ظپظ‚ط· (ط¨ظ†ظ…ظ†ط¹ ط¥ط±ط³ط§ظ„ `Authorization: Bearer` ظ‚ط¯ظٹظ… ط¹ط´ط§ظ† ظ…ظٹط¹ظ…ظ„ط´ طھط¹ط§ط±ط¶).
   * ط£ظٹ ط·ظ„ط¨ ط±ط§ظٹط­ ظ„ظ€ `/rest/v1/tasks` ط¨ظٹطھط¨ط¹طھ ظ…ط¹ط§ظ‡ `apikey` + `Authorization: Bearer <access_token>`.
3. **ط§ظ„ظ…ط²ط§ظ…ظ†ط© (Push â†’ Pull â†’ Delete):**
   * **Push (Upsert):** ط¨ظ†ط¨ط¹طھ `POST /rest/v1/tasks?on_conflict=id` ظ…ط¹ Header `Prefer: resolution=merge-duplicates,return=representation`. ط¯ظ‡ ظ…ط¹ظ†ط§ظ‡: ظ„ظˆ ط§ظ„ظ€ `id` ظ…ط´ ظ…ظˆط¬ظˆط¯ ط§ط¹ظ…ظ„ InsertطŒ ظˆظ„ظˆ ظ…ظˆط¬ظˆط¯ ط­ط¯ط«ظ‡ (Update) ظˆط±ط¬ط¹ ط§ظ„طµظپ ط§ظ„ظ…ط­ط¯ط«.
   * **Pull:** ط¨ظ†ط¨ط¹طھ `GET /rest/v1/tasks?select=*&is_deleted=eq.false&order=updated_at.desc`.
   * **Delete:** ط¨ظ†ط¨ط¹طھ `DELETE /rest/v1/tasks?id=eq.<task_id>`.
4. **ط§ظ„طھط¹ط§ظ…ظ„ ظ…ط¹ ط§ظ†طھظ‡ط§ط، ط§ظ„ط¬ظ„ط³ط© (`401`):**
   * ظ„ظˆ ط§ظ„ظ€ JWT ط§ظ†طھظ‡طھ طµظ„ط§ط­ظٹطھظ‡طŒ `AuthInterceptor.onError` ط¨ظٹظˆظ‚ظپ ط§ظ„ط·ظ„ط¨ ظ…ط¤ظ‚طھظ‹ط§ ط¨ظ€ `Completer` (ط¹ط´ط§ظ† ظ„ظˆ ظپظٹظ‡ 5 ط·ظ„ط¨ط§طھ ظپظٹ ظ†ظپط³ ط§ظ„ظ„ط­ط¸ط© ظٹط¹ظ…ظ„ Refresh ظ…ط±ط© ظˆط§ط­ط¯ط© ط¨ط³)طŒ ظٹط¨ط¹طھ `POST /auth/v1/token?grant_type=refresh_token`طŒ ظٹط­ظپط¸ ط§ظ„طھظˆظƒظ† ط§ظ„ط¬ط¯ظٹط¯طŒ ظˆظٹط¹ظٹط¯ ط¥ط±ط³ط§ظ„ ط§ظ„ط·ظ„ط¨ ط§ظ„ط£طµظ„ظٹ طھظ„ظ‚ط§ط¦ظٹظ‹ط§. ظ„ظˆ ط§ظ„ظ€ Refresh ظپط´ظ„طŒ ط¨ظٹظ…ط³ط­ ط§ظ„ط¬ظ„ط³ط© ظˆظٹط±ط¬ط¹ ط§ظ„ظ…ط³طھط®ط¯ظ… ظ„طµظپط­ط© Login ط¨ط±ط³ط§ظ„ط© ظ…ظ†ط¸ظ…ط©.

### ط®ط·ظˆط§طھ طھط´ط؛ظٹظ„ Supabase ط¹ظ…ظ„ظٹظ‹ط§ ظپظٹ 3 ط¯ظ‚ط§ط¦ظ‚
1. ط§ط¯ط®ظ„ ط¹ظ„ظ‰ [Supabase Dashboard](https://supabase.com/dashboard) ظˆط§ط¹ظ…ظ„ **New Project**.
2. ظ…ظ† ط§ظ„ظ‚ط§ط¦ظ…ط© ط§ظ„ط¬ط§ظ†ط¨ظٹط© ط§ظپطھط­ **SQL Editor**طŒ ط§ظ„طµظ‚ ظ…ط­طھظˆظ‰ ظ…ظ„ظپ `supabase_schema.sql` ظˆط§ط¶ط؛ط· **Run**.
3. ظ…ظ† **Project Settings â†’ API** ط§ظ†ط³ط®:
   * **Project URL** (`https://<project-ref>.supabase.co`)
   * **anon / public key** (`eyJ...`)
4. ط´ط؛ظ‘ظ„ ط§ظ„طھط·ط¨ظٹظ‚ ط¨ط§ظ„ط£ظ…ط± ط¯ظ‡:
   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
   ```
   *(ظ„ظˆ ط¹ط§ظٹط² طھط¬ط±ط¨ط© ظپظˆط±ظٹط© ط¨ط¯ظˆظ† طھط£ظƒظٹط¯ ط¥ظٹظ…ظٹظ„ ط£ط«ظ†ط§ط، ط§ظ„طھط·ظˆظٹط±: ظ…ظ† **Authentication â†’ Providers â†’ Email** ط§ظ‚ظپظ„ ط®ظٹط§ط± **Confirm email** ظ…ط¤ظ‚طھظ‹ط§.)*

## 3. طھط±ظ‚ظٹط© SQLite ظ…ظ† Version 1 ط¥ظ„ظ‰ Version 2 (`LocalDatabase`)

ط¹ظ†ط¯ظ…ط§ طھط¶ظٹظپ ط£ط¹ظ…ط¯ط© ط¬ط¯ظٹط¯ط© ظپظٹ طھط·ط¨ظٹظ‚ ظ…ظˆط¬ظˆط¯ ط¨ط§ظ„ظپط¹ظ„ ط¹ظ„ظ‰ ط£ط¬ظ‡ط²ط© ط§ظ„ظ…ط³طھط®ط¯ظ…ظٹظ†طŒ ظ…ط§ظٹظ†ظپط¹ط´ طھط¹ط¯ظ„ `CREATE TABLE` ط¨ط³طŒ ظ„ط£ظ† `onCreate` ط¨طھط´طھط؛ظ„ **ظ„ظ„ظ…ط³طھط®ط¯ظ… ط§ظ„ط¬ط¯ظٹط¯ ظپظ‚ط·** ط§ظ„ظ„ظٹ ظ…ط¹ظ†ط¯ظˆط´ ظ‚ط§ط¹ط¯ط© ط¨ظٹط§ظ†ط§طھ ظ‚ط¨ظ„ ظƒط¯ظ‡.

ط¹ظ„ط´ط§ظ† ظƒط¯ظ‡ ظ‚ط³ظ…ظ†ط§ ط§ظ„طھط±ظ‚ظٹط© ظپظٹ `LocalDatabase` ظ„ط¬ط²ط¦ظٹظ†:
* **ط±ظپط¹ `_databaseVersion = 2`.**
* **`_onCreate` (ظ…ط³طھط®ط¯ظ… ط¬ط¯ظٹط¯):** ط¨ظٹط¨ظ†ظٹ ط¬ط¯ظˆظ„ `tasks` ظ…ط¨ط§ط´ط±ط© ط¨ظƒظ„ ط§ظ„ط£ط¹ظ…ط¯ط© ط§ظ„ط¬ط¯ظٹط¯ط© (`category`, `recurrence`, `subtasks_json`, `reminder_minutes`, `completed_at`) + ط¬ط¯ظˆظ„ `app_settings`.
* **`_onUpgrade` (ظ…ط³طھط®ط¯ظ… ظ‚ط¯ظٹظ… ط¹ظ„ظ‰ v1):** ط¨ظٹطھط£ظƒط¯ `if (oldVersion < 2)` ظˆظٹظ†ظپط° `ALTER TABLE tasks ADD COLUMN ...` ط¨ظ‚ظٹظ… ط§ظپطھط±ط§ط¶ظٹط© ط¢ظ…ظ†ط© (`DEFAULT 'general'`, `DEFAULT 0`, `DEFAULT '[]'`)طŒ ط«ظ… ظٹظ†ط´ط¦ ط¬ط¯ظˆظ„ `app_settings` ط¨ظ€ `CREATE TABLE IF NOT EXISTS`. ط¨ظƒط¯ظ‡ ظ…ظپظٹط´ ظ…ظ‡ظ…ط© ظˆط§ط­ط¯ط© ظ‚ط¯ظٹظ…ط© ط¨طھط¶ظٹط¹.

### ط¬ط¯ظˆظ„ `app_settings` ظˆظ‚ط§ط¹ط¯ط© `PRAGMA busy_timeout`
* ط¨ط¯ظ„ ط¥ط¶ط§ظپط© ظ…ظƒطھط¨ط© `shared_preferences` ظ„ظ…ط¬ط±ط¯ ط­ظپط¸ ظ‚ظٹظ…ط© ظˆط§ط­ط¯ط© (ط§ظ„ط«ظٹظ…)طŒ ط£ط¶ظپظ†ط§ ط¬ط¯ظˆظ„ Key-Value ط¨ط³ظٹط· (`app_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)`) ظ…ط¹ ط¯ط§ظ„طھظٹظ† `getSetting` ظˆ`setSetting`.
* ظپظٹ `onConfigure` ط¨ظ†ط³طھط®ط¯ظ…:
  ```dart
  await db.execute('PRAGMA foreign_keys = ON');
  await db.rawQuery('PRAGMA busy_timeout = 5000');
  ```
  ط§ط³طھط®ط¯ط§ظ… `rawQuery` ظ…ط¹ `busy_timeout` ط¶ط±ظˆط±ظٹ ط¬ط¯ظ‹ط§ ط¹ظ„ظ‰ Android ظ„ط£ظ† `SQLiteDatabase.execSQL()` (ط§ظ„ظ„ظٹ ط¨طھظ†ط§ط¯ظٹظ‡ط§ `db.execute`) ط¨طھط±ظ…ظٹ `DatabaseException` ظ„ظˆ ط§ظ„ظ€ PRAGMA ط±ط¬ظ‘ط¹طھ طµظپ ظ†طھظٹط¬ط© (`[5000]`)طŒ ط¨ط¹ظƒط³ `sqflite_common_ffi` ظپظٹ ط§ط®طھط¨ط§ط±ط§طھ ط§ظ„ظƒظ…ط¨ظٹظˆطھط±.

## 4. ط´ط±ط­ ط§ظ„ظ€ Logic ط¨طھط§ط¹ ط§ظ„ط¥ط¶ط§ظپط§طھ ط§ظ„ط³ط±ظٹط¹ط© ظˆطھط­ط³ظٹظ†ط§طھ ط§ظ„ظ€ UX

### ط§ظ„ظ…ظ‡ط§ظ… ط§ظ„ظپط±ط¹ظٹط© (Subtasks / Checklists)
* **ط§ظ„ظ†ظ…ظˆط°ط¬:** ظƒظ„ ط¹ظ†طµط± ط¹ط¨ط§ط±ط© ط¹ظ† `SubTask(id, title, isCompleted)` ط¯ط§ط®ظ„ `List<SubTask>` ظپظٹ `TaskEntity`.
* **ط§ظ„طھط®ط²ظٹظ† ط§ظ„ظ…ط²ط¯ظˆط¬:** ظپظٹ SQLite ط¨طھطھط­ظˆظ„ ظ„ظ†طµ ظپظٹ ط¹ظ…ظˆط¯ `subtasks_json` ط¹ط¨ط± `jsonEncode`طŒ ظˆظپظٹ Supabase ط¨طھطھط¨ط¹طھ ظƒظ€ `List` ط·ط¨ظٹط¹ظٹط© ظ„ط¹ظ…ظˆط¯ `subtasks` ظ…ظ† ظ†ظˆط¹ `JSONB`. ط¯ط§ظ„ط© `TaskModel.fromJson` ط¨طھظ‚ط±ط£ ط§ظ„ط´ظƒظ„ظٹظ† ط¨ط³ظ„ط§ط³ط© (`json['subtasks'] ?? json['subtasks_json']`).
* **ط§ظ„ظ†ط³ط¨ط© ظˆط§ظ„طھظپط§ط¹ظ„:** `task.subtaskProgress` ط¨طھط­ط³ط¨ `done / total` ظ„ط¹ط±ط¶ ط´ط±ظٹط· ط§ظ„طھظ‚ط¯ظ… ط§ظ„ظ…طµط؛ط± (`2/4`) ط¹ظ„ظ‰ `TaskCard`طŒ ظˆظپظٹ طµظپط­ط© ط§ظ„طھظپط§طµظٹظ„ `TasksCubit.toggleSubtask(task, subtaskId)` ط¨طھظ‚ظ„ط¨ ط­ط§ظ„ط© ط§ظ„ط¹ظ†طµط± ظˆطھط¹ظ„ظ… ط§ظ„ظ…ظ‡ظ…ط© `isSynced = false` ط¹ط´ط§ظ† ط§ظ„طھط؛ظٹظٹط± ظٹطھط±ظپط¹ ظ„ظ„ط³ظٹط±ظپط±.

### ط§ظ„طھطµظ†ظٹظپط§طھ (Categories)
* ط£ط¶ظپظ†ط§ `enum TaskCategory` ط¨ط§ظ„ظ‚ظٹظ… (`general`, `work`, `study`, `personal`, `urgent`) ظ…ط¹ `fromString` ط¢ظ…ظ†ط© طھط±ط¬ط¹ `general` ظ„ظˆ ط§ظ„ظ‚ظٹظ…ط© ط؛ظٹط± ظ…ط¹ط±ظˆظپط©.
* ظپظٹ `TasksLoaded` ط£ط¶ظپظ†ط§ `TaskCategory? selectedCategory` ط¨طھطھط¬ظ…ط¹ ظ…ط¹ ط¨ط§ظ‚ظٹ ط§ظ„ظپظ„ط§طھط± ظˆط§ظ„ط¨ط­ط« ظپظٹ `filteredTasks`طŒ ظˆطھط¸ظ‡ط± ظƒظ€ `GlassPill` ظ…ظ„ظˆظ†ط© ط¹ظ„ظ‰ ط§ظ„ظƒط§ط±طھ ظˆظپظٹ ط´ط±ظٹط· ط§ظ„ظپظ„طھط±ط©.

### ط§ظ„طھظƒط±ط§ط± ط§ظ„طھظ„ظ‚ط§ط¦ظٹ (Recurring Tasks)
* `enum TaskRecurrence` ط¨ظٹط¯ط¹ظ… `none (0)`, `daily (1)`, `weekly (2)`, `monthly (3)`.
* ط§ظ„ظ…ظ†ط·ظ‚ ط§ظ„ط£ط³ط§ط³ظٹ ط¬ظˆظ‡ `TaskRepositoryImpl.toggleComplete(id)`: ظ„ظ…ط§ ط§ظ„ظ…ظ‡ظ…ط© طھطھط­ظˆظ„ ظ…ظ† `false â†’ true` ظˆظƒط§ظ†طھ ظ…طھظƒط±ط±ط©:
  1. ط§ظ„ظ…ظ‡ظ…ط© ط§ظ„ط­ط§ظ„ظٹط© ط¨طھطھط¹ظ„ظ… ظ…ظƒطھظ…ظ„ط© (`isCompleted = true`, `completedAt = nowUtc`).
  2. ط¨ظ†ظˆظ„ظ‘ط¯ ظ…ظ‡ظ…ط© ط¬ط¯ظٹط¯ط© ط¨ظ€ `Uuid().v4()`طŒ ظ†ظپط³ ط§ظ„ط¹ظ†ظˆط§ظ† ظˆط§ظ„طھظپط§طµظٹظ„ ظˆط§ظ„طھطµظ†ظٹظپ ظˆط§ظ„ط£ظˆظ„ظˆظٹط© ظˆط§ظ„طھظƒط±ط§ط± ظˆط§ظ„طھظ†ط¨ظٹظ‡طŒ ظ„ظƒظ† **ط¨ظ†طµظپظ‘ط± ظƒظ„ ط§ظ„ظ€ Subtasks (`isCompleted: false`)** ظˆط¨ظ†ط­ط³ط¨ `dueDate` ط§ظ„ط¬ط¯ظٹط¯ (`+1 ظٹظˆظ…` ط£ظˆ `+7 ط£ظٹط§ظ…` ط£ظˆ `+1 ط´ظ‡ط±` ظ…ط¹ ظ…ط¹ط§ظ„ط¬ط© ظ†ظ‡ط§ظٹط© ط§ظ„ط´ظ‡ظˆط± ط²ظٹ 31 ظٹظ†ط§ظٹط± â†’ 28 ظپط¨ط±ط§ظٹط±).
  3. ط§ظ„ظ…ظ‡ظ…ط© ط§ظ„ط¬ط¯ظٹط¯ط© ط¨طھطھط­ظپط¸ ط¨ظ€ `isSynced = false` ط¹ط´ط§ظ† `SyncService` ظٹط±ظپط¹ظ‡ط§ طھظ„ظ‚ط§ط¦ظٹظ‹ط§ ظ„ظ€ Supabase ظپظٹ ط£ظ‚ط±ط¨ ظ…ط²ط§ظ…ظ†ط©.

### ط§ظ„طھظ†ط¨ظٹظ‡ط§طھ ط§ظ„ظ…ط­ظ„ظٹط© (Local Notifications)
* **`NotificationService`** ط¨ظٹط؛ظ„ظپ `flutter_local_notifications` (ط¥طµط¯ط§ط± v22 ط¨ظ€ named parameters) ظˆ`timezone`.
* **ظ…طھط·ظ„ط¨ط§طھ Android:** طھظپط¹ظٹظ„ `isCoreLibraryDesugaringEnabled = true` ظ…ط¹ `com.android.tools:desugar_jdk_libs:2.1.4` ظپظٹ `build.gradle.kts`طŒ ظˆط¥ط¶ط§ظپط© طµظ„ط§ط­ظٹط§طھ `POST_NOTIFICATIONS` ظˆ`RECEIVE_BOOT_COMPLETED` ظˆ`ScheduledNotificationReceiver` / `ScheduledNotificationBootReceiver` ظپظٹ `AndroidManifest.xml`.
* **ظ…ط¹ط±ظ‘ظپ ط«ط§ط¨طھ (Stable ID):** ط¨ظ†ط­ط³ط¨ `task.id.hashCode & 0x7FFFFFFF` ط¹ط´ط§ظ† ظ†ط·ظ„ط¹ ط±ظ‚ظ… ظ…ظˆط¬ط¨ 32-bit ط«ط§ط¨طھ ظ„ظƒظ„ ظ…ظ‡ظ…ط©. ظƒط¯ظ‡ ظ„ظˆ ط§ظ„ظ…ط³طھط®ط¯ظ… ط¹ط¯ظ‘ظ„ ظˆظ‚طھ ط§ظ„ظ…ظ‡ظ…ط© ط£ظˆ ظ…ط³ط­ظ‡ط§ ط£ظˆ ط®ظ„طµظ‡ط§طŒ ط¨ظ†ظ‚ط¯ط± ظ†ظ„ط؛ظٹ ط§ظ„طھظ†ط¨ظٹظ‡ ط§ظ„ظ‚ط¯ظٹظ… ط¨ط¯ظ‚ط© ط¨ط¯ظˆظ† طھط®ط²ظٹظ† ID ط¥ط¶ط§ظپظٹ.
* **ط£ظ…ط§ظ† ط§ظ„طµظ„ط§ط­ظٹط§طھ ط¹ظ„ظ‰ Android 12+:** ط¨ظ†ط·ظ„ط¨ طµظ„ط§ط­ظٹط© ط§ظ„ط¥ط´ط¹ط§ط±ط§طھ ط¹ظ†ط¯ ط£ظˆظ„ ط¬ط¯ظˆظ„ط© ظپط¹ظ„ظٹط© (ظ…ط´ ظپظٹ ظˆط´ ط§ظ„ظ…ط³طھط®ط¯ظ… ط¹ظ„ظ‰ ط´ط§ط´ط© ط§ظ„ط¯ط®ظˆظ„)طŒ ظˆط¨ظ†ط³طھط®ط¯ظ… `AndroidScheduleMode.inexactAllowWhileIdle` ط¹ط´ط§ظ† ط§ظ„طھط·ط¨ظٹظ‚ ظ…ظٹظ‚ط¹ط´ ط£ط¨ط¯ظ‹ط§ ط¨ظ€ `PlatformException` ظ„ظˆ طµظ„ط§ط­ظٹط© `SCHEDULE_EXACT_ALARM` ظ…ط±ظپظˆط¶ط©.

### طھط¨ط¯ظٹظ„ ط§ظ„ط«ظٹظ… (`ThemeCubit` + `app_settings`)
* `ThemeCubit extends Cubit<ThemeMode>` ط¨ظٹظ‚ط±ط£ ظ…ظپطھط§ط­ `'theme_mode'` (`system` / `light` / `dark`) ظ…ظ† ط¬ط¯ظˆظ„ `app_settings` ط¹ظ†ط¯ طھط´ط؛ظٹظ„ ط§ظ„طھط·ط¨ظٹظ‚.
* `MaterialApp.router` ظ…ظ„ظپظˆظپط© ط¨ظ€ `BlocBuilder<ThemeCubit, ThemeMode>`طŒ ظپط£ظˆظ„ ظ…ط§ ط§ظ„ظ…ط³طھط®ط¯ظ… ظٹط®طھط§ط± ط§ظ„ط«ظٹظ… ظ…ظ† ط§ظ„ظ€ Account & Sync SheetطŒ ط§ظ„ظˆط§ط¬ظ‡ط© ظƒظ„ظ‡ط§ ط¨طھطھط؛ظٹط± ظ„ط­ط¸ظٹظ‹ط§ ظˆط§ظ„ط§ط®طھظٹط§ط± ط¨ظٹطھط­ظپط¸ ظ…ط­ظ„ظٹظ‹ط§.

### ط§ظ„ط¥ط­طµط§ط¦ظٹط§طھ ط§ظ„ط£ط³ط¨ظˆط¹ظٹط© (`WeeklyInsightsCard` ظˆ`completed_at`)
* **ظ„ظٹظ‡ ظپطµظ„ظ†ط§ `completed_at` ط¹ظ† `updated_at`طں** ظ„ط£ظ†ظƒ ظ„ظˆ ط®ظ„طµطھ ظ…ظ‡ظ…ط© ظٹظˆظ… ط§ظ„ط¥ط«ظ†ظٹظ† ظˆط±ط¬ط¹طھ ط¹ط¯ظ‘ظ„طھ ظˆطµظپظ‡ط§ ط£ظˆ ط§طھط²ط§ظ…ظ†طھ ظٹظˆظ… ط§ظ„ط®ظ…ظٹط³طŒ `updated_at` ط¨ظٹطھط؛ظٹط± ظ„ظ„ط®ظ…ظٹط³طŒ ظˆط¯ظ‡ ظƒط§ظ† ظ‡ظٹط¨ظˆط¸ ط¯ظ‚ط© ط§ظ„ط±ط³ظ… ط§ظ„ط¨ظٹط§ظ†ظٹ ظˆط§ظ„ظ€ Streak. ظˆط¬ظˆط¯ ط¹ظ…ظˆط¯ `completed_at` ظ…ط³طھظ‚ظ„ ط¨ظٹط¶ظ…ظ† طھط³ط¬ظٹظ„ طھط§ط±ظٹط® ط§ظ„ط¥ظ†ط¬ط§ط² ط§ظ„ط­ظ‚ظٹظ‚ظٹ ظپظ‚ط· (ظˆط¨ظٹطھظ…ط³ط­ ظ„ظˆ ط§ظ„ظ…ط³طھط®ط¯ظ… ط£ظ„ط؛ظ‰ ط¹ظ„ط§ظ…ط© ط§ظ„طµط­).
* **`WeeklyInsightsCard`** ط¨ظٹط¬ظ…ط¹ ط§ظ„ظ…ظ‡ط§ظ… ط§ظ„ظ…ظƒطھظ…ظ„ط© ظ„ط¢ط®ط± 7 ط£ظٹط§ظ…طŒ ظٹط±ط³ظ… 7 ط£ط¹ظ…ط¯ط© ظ…طھط¯ط±ط¬ط© ط¨ظ€ `FractionallySizedBox` (ط®ظپظٹظپط© ط¬ط¯ظ‹ط§ ط¹ظ„ظ‰ ط§ظ„ط£ط¯ط§ط،)طŒ ظˆظٹط­ط³ط¨ ط§ظ„ظ€ **Streak** ط¨ط§ظ„ط±ط¬ظˆط¹ ظٹظˆظ… ط¨ظٹظˆظ… ظ…ظ† ط§ظ„ظ†ظ‡ط§ط±ط¯ط© ط·ظˆظ„ ظ…ط§ ظƒظ„ ظٹظˆظ… ظپظٹظ‡ ظ…ظ‡ظ…ط© ظ…ظƒطھظ…ظ„ط© ط¹ظ„ظ‰ ط§ظ„ط£ظ‚ظ„.

### ط¹ط±ط¶ ط§ظ„طھظ‚ظˆظٹظ… (`CalendarAgendaView`)
* ط´ط±ظٹط· ط£ظپظ‚ظٹ ط²ط¬ط§ط¬ظٹ ظ„ظ€ 14 ظٹظˆظ… ظ‚ط¯ط§ظ… ظٹط¹ط±ط¶ ط§ط³ظ… ط§ظ„ظٹظˆظ…طŒ ط±ظ‚ظ…ظ‡طŒ ظˆظ†ظ‚ط·ط© ط¶ظˆط¦ظٹط© طµط؛ظٹط±ط© ظ„ظˆ ظپظٹظ‡ ظ…ظ‡ط§ظ… ظ…ط³طھط­ظ‚ط© ظپظٹ ط§ظ„ظٹظˆظ… ط¯ظ‡.
* طھط­طھ ط§ظ„ط´ط±ظٹط· ط¨ظٹط¹ط±ط¶ ظ…ظ‡ط§ظ… ط§ظ„ظٹظˆظ… ط§ظ„ظ…ط®طھط§ط± ط¨ظ†ظپط³ `TaskCard` (ظ…ط¹ ظ†ظپط³ ط£ط²ط±ط§ط± ط§ظ„ط¥ظƒظ…ط§ظ„ ظˆط§ظ„طھظپط§طµظٹظ„ ظˆط§ظ„ط­ط°ظپ)طŒ ط¨ط§ظ„ط¥ط¶ط§ظپط© ظ„ط²ط± **Unscheduled** ظ„ط¹ط±ط¶ ط§ظ„ظ…ظ‡ط§ظ… ط§ظ„ظ„ظٹ ظ…ظ„ظ‡ط§ط´ `dueDate`.

### ط§ظ„ظ†ط³ط® ط§ظ„ط§ط­طھظٹط§ط·ظٹ (`BackupService`)
* **ط§ظ„طھطµط¯ظٹط± (`exportTasksToJson`):** ط¨ظٹط³طھط¨ط¹ط¯ ط§ظ„ظ…ظ‡ط§ظ… ط§ظ„ظ…ط­ط°ظˆظپط© (`!t.isDeleted`) ظˆط¨ظٹط®ط±ط¬ JSON ظ…ظ†ط³ظ‚ (`version: 2`, `exportedAt`, `tasks: [...]`) ظٹطھظ†ط³ط® ظ„ظ„ظ€ Clipboard ط¨ط¶ط؛ط·ط© ظˆط§ط­ط¯ط© ظ…ظ† Account Sheet.
* **ط§ظ„ط§ط³طھظٹط±ط§ط¯ (`parseTasksFromJson` + `TasksCubit.importTasks`):** ط¨ظٹطھط­ظ‚ظ‚ ظ…ظ† طµط­ط© طµظٹط؛ط© ط§ظ„ظ€ JSON (ظˆظٹط±ظ…ظٹ `FormatException` ظˆط§ط¶ط­ط© ظ„ظˆ ط§ظ„ظ†طµ ط؛ظ„ط·)طŒ ظˆظٹط­ظˆظ„ ظƒظ„ ظ…ظ‡ظ…ط© ظ„ظ€ `TaskModel` ظ…ط¹ ط¥ط¬ط¨ط§ط± **`isSynced: false`** ط¹ط´ط§ظ† ط§ظ„ظ…ظ‡ط§ظ… ط§ظ„ظ…ط³طھظˆط±ط¯ط© طھط¯ط®ظ„ ط·ط§ط¨ظˆط± ط§ظ„ظ€ Push ظˆطھطھط±ظپط¹ ظ„ظ€ Supabase طھظ„ظ‚ط§ط¦ظٹظ‹ط§ ظپظٹ ط§ظ„ظ…ط²ط§ظ…ظ†ط© ط§ظ„ط¬ط§ظٹط©.