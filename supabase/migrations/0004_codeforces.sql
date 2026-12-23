-- Phase 9 (optional Codeforces module): nullable problem_key column on tasks.
-- Safe and backward-compatible: existing rows remain NULL.
ALTER TABLE public.tasks
  ADD COLUMN IF NOT EXISTS problem_key TEXT;
