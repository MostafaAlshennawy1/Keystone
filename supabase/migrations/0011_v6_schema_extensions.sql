-- 0011_v6_schema_extensions.sql
-- Keystone SQLite v5 -> v6 companion migration:
--   1. tasks.estimated_minutes (T1.5)
--   2. focus_sessions.reflection_note & focus_quality (T1.5)
--   3. public.habits (T2.7) with tombstone dominance + LWW
--   4. public.habit_logs (T2.7) with LWW ONLY (reusable deterministic PK 'habitId:YYYY-MM-DD')

-- 1. Tasks: estimated focused minutes
ALTER TABLE public.tasks
  ADD COLUMN IF NOT EXISTS estimated_minutes integer CHECK (estimated_minutes IS NULL OR estimated_minutes >= 0);

-- 2. Focus sessions: optional post-block reflection & quality rating
ALTER TABLE public.focus_sessions
  ADD COLUMN IF NOT EXISTS reflection_note text,
  ADD COLUMN IF NOT EXISTS focus_quality text CHECK (
    focus_quality IS NULL OR focus_quality IN ('deep', 'steady', 'distracted')
  );

-- 3. Habits table
CREATE TABLE IF NOT EXISTS public.habits (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  id text NOT NULL,
  title text NOT NULL,
  target_days_mask integer NOT NULL DEFAULT 127,
  sort_order integer NOT NULL DEFAULT 0,
  archived smallint NOT NULL DEFAULT 0,
  is_deleted smallint NOT NULL DEFAULT 0,
  updated_at text NOT NULL,
  PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_habits_user_updated
  ON public.habits (user_id, updated_at, id);

ALTER TABLE public.habits ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "habits_select_own" ON public.habits;
CREATE POLICY "habits_select_own" ON public.habits
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "habits_insert_own" ON public.habits;
CREATE POLICY "habits_insert_own" ON public.habits
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "habits_update_own" ON public.habits;
CREATE POLICY "habits_update_own" ON public.habits
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "habits_delete_own" ON public.habits;
CREATE POLICY "habits_delete_own" ON public.habits
  FOR DELETE USING (auth.uid() = user_id);

-- 4. Habit logs table (deterministic PK: '${habitId}:${YYYY-MM-DD}')
CREATE TABLE IF NOT EXISTS public.habit_logs (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  id text NOT NULL,
  habit_id text NOT NULL,
  day text NOT NULL,
  completed smallint NOT NULL DEFAULT 1,
  is_deleted smallint NOT NULL DEFAULT 0,
  updated_at text NOT NULL,
  PRIMARY KEY (user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_habit_logs_user_updated
  ON public.habit_logs (user_id, updated_at, id);

CREATE INDEX IF NOT EXISTS idx_habit_logs_user_day
  ON public.habit_logs (user_id, day);

ALTER TABLE public.habit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "habit_logs_select_own" ON public.habit_logs;
CREATE POLICY "habit_logs_select_own" ON public.habit_logs
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "habit_logs_insert_own" ON public.habit_logs;
CREATE POLICY "habit_logs_insert_own" ON public.habit_logs
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "habit_logs_update_own" ON public.habit_logs;
CREATE POLICY "habit_logs_update_own" ON public.habit_logs
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "habit_logs_delete_own" ON public.habit_logs;
CREATE POLICY "habit_logs_delete_own" ON public.habit_logs
  FOR DELETE USING (auth.uid() = user_id);

-- Triggers:
--   public.habits -> BOTH tombstone dominance (trg_a_*) AND LWW (trg_z_*)
--   public.habit_logs -> LWW ONLY (trg_z_*), NO tombstone trigger (reusable PK)
DO $$
BEGIN
  IF to_regprocedure('public.enforce_smallint_tombstone()') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_a_enforce_habits_tombstone ON public.habits;
    CREATE TRIGGER trg_a_enforce_habits_tombstone
      BEFORE UPDATE ON public.habits
      FOR EACH ROW EXECUTE FUNCTION public.enforce_smallint_tombstone();
  END IF;

  IF to_regprocedure('public.enforce_server_lww_text()') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_z_enforce_habits_lww ON public.habits;
    CREATE TRIGGER trg_z_enforce_habits_lww
      BEFORE UPDATE ON public.habits
      FOR EACH ROW EXECUTE FUNCTION public.enforce_server_lww_text();

    DROP TRIGGER IF EXISTS trg_z_enforce_habit_logs_lww ON public.habit_logs;
    CREATE TRIGGER trg_z_enforce_habit_logs_lww
      BEFORE UPDATE ON public.habit_logs
      FOR EACH ROW EXECUTE FUNCTION public.enforce_server_lww_text();
  END IF;
END;
$$;
