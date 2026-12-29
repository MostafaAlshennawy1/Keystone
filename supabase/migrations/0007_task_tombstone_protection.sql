-- 0007_task_tombstone_protection.sql
-- Enforces tombstone dominance on public.tasks (boolean is_deleted, timestamptz updated_at)
-- AND on companion soft-delete tables from 0005 (SMALLINT is_deleted, TEXT updated_at).
-- Preserves OLD row payload on resurrection attempts so stale edits never clobber tombstones.

CREATE OR REPLACE FUNCTION public.enforce_task_tombstone()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_new_ts timestamptz := NEW.updated_at;
BEGIN
  IF OLD.is_deleted = true AND NEW.is_deleted = false THEN
    -- Stale or offline resurrection attempt: preserve the stored tombstone
    -- payload intact. If the incoming edit is strictly newer than the
    -- tombstone, bump updated_at past OLD, incoming NEW, and server now()
    -- so even a device with a fast clock pulls the tombstone back.
    IF v_new_ts <= OLD.updated_at THEN
      RETURN OLD;
    END IF;
    NEW := OLD;
    NEW.updated_at := GREATEST(OLD.updated_at, v_new_ts, now()) + interval '1 millisecond';
  ELSIF OLD.is_deleted = false AND NEW.is_deleted = true THEN
    -- Deletion arriving over a newer edit: ensure updated_at advances past
    -- the existing row so other devices' delta pulls pick up the tombstone.
    IF v_new_ts <= OLD.updated_at THEN
      NEW.updated_at := GREATEST(OLD.updated_at, now()) + interval '1 millisecond';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_task_tombstone ON public.tasks;
DROP TRIGGER IF EXISTS trg_a_enforce_task_tombstone ON public.tasks;
CREATE TRIGGER trg_a_enforce_task_tombstone
BEFORE UPDATE ON public.tasks
FOR EACH ROW
EXECUTE FUNCTION public.enforce_task_tombstone();

-- Companion tables from 0005 use SMALLINT is_deleted (0/1) and TEXT ISO-8601 updated_at.
CREATE OR REPLACE FUNCTION public.enforce_smallint_tombstone()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
DECLARE
  v_old_ts timestamptz := OLD.updated_at::timestamptz;
  v_new_ts timestamptz := NEW.updated_at::timestamptz;
BEGIN
  IF OLD.is_deleted = 1 AND NEW.is_deleted = 0 THEN
    IF v_new_ts <= v_old_ts THEN
      RETURN OLD;
    END IF;
    NEW := OLD;
    NEW.updated_at := to_char(
      (GREATEST(v_old_ts, v_new_ts, now()) + interval '1 millisecond') AT TIME ZONE 'UTC',
      'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
    );
  ELSIF OLD.is_deleted = 0 AND NEW.is_deleted = 1 THEN
    IF v_new_ts <= v_old_ts THEN
      NEW.updated_at := to_char(
        (GREATEST(v_old_ts, now()) + interval '1 millisecond') AT TIME ZONE 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
      );
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DO $$
DECLARE
  v_table text;
  -- Exclude daily_plan: uses reusable deterministic PKs ('YYYY-MM-DD:slotIndex').
  v_tables text[] := ARRAY['focus_sessions', 'proof_events'];
BEGIN
  FOREACH v_table IN ARRAY v_tables LOOP
    IF to_regclass(format('public.%I', v_table)) IS NOT NULL THEN
      EXECUTE format('DROP TRIGGER IF EXISTS trg_a_enforce_%I_tombstone ON public.%I', v_table, v_table);
      EXECUTE format(
        'CREATE TRIGGER trg_a_enforce_%I_tombstone BEFORE UPDATE ON public.%I '
        'FOR EACH ROW EXECUTE FUNCTION public.enforce_smallint_tombstone()',
        v_table, v_table
      );
    END IF;
  END LOOP;
END;
$$;
