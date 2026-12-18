-- SyncPulse Supabase Schema & Row Level Security (RLS)
-- Paste and run this script inside your Supabase Project -> SQL Editor.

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

create index if not exists idx_tasks_user_updated
  on public.tasks (user_id, updated_at desc);

alter table public.tasks enable row level security;

drop policy if exists "Users select own tasks" on public.tasks;
create policy "Users select own tasks"
  on public.tasks for select
  using (auth.uid() = user_id);

drop policy if exists "Users insert own tasks" on public.tasks;
create policy "Users insert own tasks"
  on public.tasks for insert
  with check (auth.uid() = user_id);

drop policy if exists "Users update own tasks" on public.tasks;
create policy "Users update own tasks"
  on public.tasks for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users delete own tasks" on public.tasks;
create policy "Users delete own tasks"
  on public.tasks for delete
  using (auth.uid() = user_id);

-- Table privileges. Tables created in the SQL editor do NOT get these
-- automatically (unlike tables created via the Table Editor UI), and
-- without them PostgREST rejects every request from a signed-in user with
-- 42501 "permission denied for table tasks" before RLS even applies.
grant select, insert, update, delete on public.tasks to authenticated;
