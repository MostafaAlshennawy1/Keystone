-- 0010_fix_daily_plan_tombstone.sql
-- Removes tombstone-dominance trigger from public.daily_plan.
-- daily_plan uses deterministic reusable PKs ('YYYY-MM-DD:slotIndex'), so
-- clearing a slot (is_deleted = 1) and later refilling or regenerating it
-- (is_deleted = 0) is a valid transition.
-- Server-side LWW protection (trg_z_enforce_daily_plan_lww from 0009) remains
-- active to reject stale pushes.

DO $$
BEGIN
  IF to_regclass('public.daily_plan') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_a_enforce_daily_plan_tombstone ON public.daily_plan;
  END IF;
END;
$$;
