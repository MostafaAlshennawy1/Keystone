-- Wave 1B Part 1: Create companion sync tables matching SQLite schema v4.
-- Does NOT alter public.tasks.

CREATE TABLE IF NOT EXISTS public.focus_sessions (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  task_id TEXT,
  started_at TEXT NOT NULL,
  ended_at TEXT,
  planned_minutes INTEGER NOT NULL DEFAULT 50,
  actual_minutes INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'running',
  kind TEXT NOT NULL DEFAULT 'focus',
  is_deleted SMALLINT NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_focus_sessions_user_ver
  ON public.focus_sessions (user_id, updated_at);

ALTER TABLE public.focus_sessions ENABLE ROW LEVEL SECURITY;

CREATE POLICY focus_sessions_select_own
  ON public.focus_sessions
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY focus_sessions_insert_own
  ON public.focus_sessions
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY focus_sessions_update_own
  ON public.focus_sessions
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY focus_sessions_delete_own
  ON public.focus_sessions
  FOR DELETE
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.proof_events (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  kind TEXT NOT NULL,
  problem_key TEXT,
  rating INTEGER,
  tags TEXT,
  occurred_at TEXT NOT NULL,
  is_deleted SMALLINT NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_proof_events_user_ver
  ON public.proof_events (user_id, updated_at);

ALTER TABLE public.proof_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY proof_events_select_own
  ON public.proof_events
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY proof_events_insert_own
  ON public.proof_events
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY proof_events_update_own
  ON public.proof_events
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY proof_events_delete_own
  ON public.proof_events
  FOR DELETE
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.daily_plan (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  day TEXT NOT NULL,
  slot_index INTEGER NOT NULL,
  task_id TEXT,
  title TEXT NOT NULL,
  problem_key TEXT,
  source TEXT NOT NULL DEFAULT 'auto',
  carried_from TEXT,
  is_done SMALLINT NOT NULL DEFAULT 0,
  is_deleted SMALLINT NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_daily_plan_user_ver
  ON public.daily_plan (user_id, updated_at);

ALTER TABLE public.daily_plan ENABLE ROW LEVEL SECURITY;

CREATE POLICY daily_plan_select_own
  ON public.daily_plan
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY daily_plan_insert_own
  ON public.daily_plan
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY daily_plan_update_own
  ON public.daily_plan
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY daily_plan_delete_own
  ON public.daily_plan
  FOR DELETE
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.unlocks (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  kind TEXT NOT NULL,
  cost_points INTEGER NOT NULL DEFAULT 0,
  unlocked_at TEXT NOT NULL,
  expires_at TEXT,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_unlocks_user_ver
  ON public.unlocks (user_id, updated_at);

ALTER TABLE public.unlocks ENABLE ROW LEVEL SECURITY;

CREATE POLICY unlocks_select_own
  ON public.unlocks
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY unlocks_insert_own
  ON public.unlocks
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY unlocks_update_own
  ON public.unlocks
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY unlocks_delete_own
  ON public.unlocks
  FOR DELETE
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.daily_stats (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  day TEXT NOT NULL,
  focus_minutes INTEGER NOT NULL DEFAULT 0,
  solves INTEGER NOT NULL DEFAULT 0,
  tasks_done INTEGER NOT NULL DEFAULT 0,
  points INTEGER NOT NULL DEFAULT 0,
  rating INTEGER NOT NULL DEFAULT 800,
  is_work_day SMALLINT NOT NULL DEFAULT 0,
  froze SMALLINT NOT NULL DEFAULT 0,
  computed_at TEXT NOT NULL,
  PRIMARY KEY (user_id, day)
);

CREATE INDEX IF NOT EXISTS idx_daily_stats_user_ver
  ON public.daily_stats (user_id, computed_at);

ALTER TABLE public.daily_stats ENABLE ROW LEVEL SECURITY;

CREATE POLICY daily_stats_select_own
  ON public.daily_stats
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY daily_stats_insert_own
  ON public.daily_stats
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY daily_stats_update_own
  ON public.daily_stats
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY daily_stats_delete_own
  ON public.daily_stats
  FOR DELETE
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.streak_freezes (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  week_key TEXT NOT NULL,
  used_on_day TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (user_id, week_key)
);

CREATE INDEX IF NOT EXISTS idx_streak_freezes_user_ver
  ON public.streak_freezes (user_id, created_at);

ALTER TABLE public.streak_freezes ENABLE ROW LEVEL SECURITY;

CREATE POLICY streak_freezes_select_own
  ON public.streak_freezes
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY streak_freezes_insert_own
  ON public.streak_freezes
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY streak_freezes_update_own
  ON public.streak_freezes
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY streak_freezes_delete_own
  ON public.streak_freezes
  FOR DELETE
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.cf_problems (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  problem_key TEXT NOT NULL,
  name TEXT NOT NULL,
  rating INTEGER,
  tags TEXT,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, problem_key)
);

CREATE INDEX IF NOT EXISTS idx_cf_problems_user_ver
  ON public.cf_problems (user_id, updated_at);

ALTER TABLE public.cf_problems ENABLE ROW LEVEL SECURITY;

CREATE POLICY cf_problems_select_own
  ON public.cf_problems
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY cf_problems_insert_own
  ON public.cf_problems
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY cf_problems_update_own
  ON public.cf_problems
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY cf_problems_delete_own
  ON public.cf_problems
  FOR DELETE
  USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.cf_submissions (
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  id BIGINT NOT NULL,
  problem_key TEXT NOT NULL,
  verdict TEXT NOT NULL,
  submitted_at TEXT NOT NULL,
  rating INTEGER,
  tags TEXT,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_cf_submissions_user_ver
  ON public.cf_submissions (user_id, updated_at);

ALTER TABLE public.cf_submissions ENABLE ROW LEVEL SECURITY;

CREATE POLICY cf_submissions_select_own
  ON public.cf_submissions
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY cf_submissions_insert_own
  ON public.cf_submissions
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY cf_submissions_update_own
  ON public.cf_submissions
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY cf_submissions_delete_own
  ON public.cf_submissions
  FOR DELETE
  USING (auth.uid() = user_id);

-- PostgREST executes authenticated user requests under the `authenticated` role.
-- Without explicit table grants, Supabase returns HTTP 403 even when RLS policies exist.
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
  public.focus_sessions,
  public.proof_events,
  public.daily_plan,
  public.unlocks,
  public.daily_stats,
  public.streak_freezes,
  public.cf_problems,
  public.cf_submissions
TO authenticated;
