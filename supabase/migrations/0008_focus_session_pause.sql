-- 0008_focus_session_pause.sql
-- Adds persisted pause state columns to public.focus_sessions matching both
-- 0005_sync_all_tables.sql (TEXT ISO-8601 UTC timestamps) and local SQLite v5.

ALTER TABLE public.focus_sessions
  ADD COLUMN IF NOT EXISTS paused_at TEXT,
  ADD COLUMN IF NOT EXISTS paused_seconds integer NOT NULL DEFAULT 0 CHECK (paused_seconds >= 0);
