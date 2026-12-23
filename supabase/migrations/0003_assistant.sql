CREATE TABLE IF NOT EXISTS public.assistant_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  token_hash TEXT UNIQUE NOT NULL,
  label TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_assistant_tokens_user_id
  ON public.assistant_tokens (user_id);

ALTER TABLE public.assistant_tokens ENABLE ROW LEVEL SECURITY;

CREATE POLICY assistant_tokens_select_own
  ON public.assistant_tokens
  FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY assistant_tokens_insert_own
  ON public.assistant_tokens
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY assistant_tokens_update_own
  ON public.assistant_tokens
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY assistant_tokens_delete_own
  ON public.assistant_tokens
  FOR DELETE
  USING (auth.uid() = user_id);
