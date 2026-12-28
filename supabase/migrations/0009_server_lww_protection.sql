-- 0009_server_lww_protection.sql
-- Prevents stale pushes (slow clock or restored backup) from overwriting
-- newer server state on public.tasks (timestamptz) and 0005 companion tables (TEXT ISO-8601).

CREATE OR REPLACE FUNCTION public.enforce_server_lww()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.updated_at < OLD.updated_at THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

-- Companion tables in 0005 store updated_at as TEXT. Cast to timestamptz so
-- Web millisecond strings (.123Z) compare chronologically against Android
-- microsecond strings (.123456Z) instead of using ASCII order.
CREATE OR REPLACE FUNCTION public.enforce_server_lww_text()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.updated_at::timestamptz < OLD.updated_at::timestamptz THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

-- daily_stats uses computed_at TEXT instead of updated_at.
CREATE OR REPLACE FUNCTION public.enforce_daily_stats_lww_text()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.computed_at::timestamptz < OLD.computed_at::timestamptz THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

-- Tasks trigger fires AFTER trg_a_enforce_task_tombstone.
DROP TRIGGER IF EXISTS trg_z_enforce_tasks_lww ON public.tasks;
CREATE TRIGGER trg_z_enforce_tasks_lww
BEFORE UPDATE ON public.tasks
FOR EACH ROW
EXECUTE FUNCTION public.enforce_server_lww();

-- Companion tables with TEXT updated_at (fire AFTER trg_a_*_tombstone).
DO $$
DECLARE
  v_table text;
  v_tables text[] := ARRAY[
    'focus_sessions',
    'proof_events',
    'daily_plan',
    'unlocks',
    'cf_problems',
    'cf_submissions'
  ];
BEGIN
  FOREACH v_table IN ARRAY v_tables LOOP
    IF to_regclass(format('public.%I', v_table)) IS NOT NULL THEN
      EXECUTE format('DROP TRIGGER IF EXISTS trg_enforce_%I_lww ON public.%I', v_table, v_table);
      EXECUTE format('DROP TRIGGER IF EXISTS trg_z_enforce_%I_lww ON public.%I', v_table, v_table);
      EXECUTE format(
        'CREATE TRIGGER trg_z_enforce_%I_lww BEFORE UPDATE ON public.%I '
        'FOR EACH ROW EXECUTE FUNCTION public.enforce_server_lww_text()',
        v_table, v_table
      );
    END IF;
  END LOOP;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.daily_stats') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_z_enforce_daily_stats_lww ON public.daily_stats;
    CREATE TRIGGER trg_z_enforce_daily_stats_lww
    BEFORE UPDATE ON public.daily_stats
    FOR EACH ROW
    EXECUTE FUNCTION public.enforce_daily_stats_lww_text();
  END IF;
END;
$$;
