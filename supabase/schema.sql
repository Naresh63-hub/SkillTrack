-- ============================================================================
-- SkillTrack Cloud Database, Live Realtime Sync & Storage Schema
-- Run this script once in your Supabase Dashboard -> SQL Editor.
-- ============================================================================

-- 1. Unified Sync Table for all 29 SkillTrack entities + user preferences
CREATE TABLE IF NOT EXISTS public.sync_entities (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  table_name TEXT NOT NULL,
  data JSONB NOT NULL DEFAULT '{}'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now()),
  is_deleted BOOLEAN NOT NULL DEFAULT false
);

CREATE INDEX IF NOT EXISTS idx_sync_entities_user_updated
  ON public.sync_entities (user_id, updated_at ASC);

CREATE INDEX IF NOT EXISTS idx_sync_entities_user_table
  ON public.sync_entities (user_id, table_name);

-- Ensure full row data is broadcast over Supabase Realtime updates
ALTER TABLE public.sync_entities REPLICA IDENTITY FULL;

ALTER TABLE public.sync_entities ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own sync entities" ON public.sync_entities;
CREATE POLICY "Users can view their own sync entities"
  ON public.sync_entities
  FOR SELECT
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own sync entities" ON public.sync_entities;
CREATE POLICY "Users can insert their own sync entities"
  ON public.sync_entities
  FOR INSERT
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own sync entities" ON public.sync_entities;
CREATE POLICY "Users can update their own sync entities"
  ON public.sync_entities
  FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own sync entities" ON public.sync_entities;
CREATE POLICY "Users can delete their own sync entities"
  ON public.sync_entities
  FOR DELETE
  USING (auth.uid() = user_id);

-- Enable Supabase Realtime replication for live Web <-> Mobile updates
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'sync_entities'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.sync_entities;
  END IF;
END $$;

-- 2. Public Recruiter Portfolio Snapshot Table (for /#/p/<handle> web links)
CREATE TABLE IF NOT EXISTS public.public_portfolios (
  handle TEXT PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc', now())
);

CREATE INDEX IF NOT EXISTS idx_public_portfolios_user
  ON public.public_portfolios (user_id);

ALTER TABLE public.public_portfolios ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can read public portfolios" ON public.public_portfolios;
CREATE POLICY "Anyone can read public portfolios"
  ON public.public_portfolios
  FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Owners can manage their public portfolio" ON public.public_portfolios;
CREATE POLICY "Owners can manage their public portfolio"
  ON public.public_portfolios
  FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- 3. Cross-Device Media Storage Bucket (Certificates & Project Previews)
INSERT INTO storage.buckets (id, name, public)
VALUES ('student-assets', 'student-assets', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Public read access for student assets" ON storage.objects;
CREATE POLICY "Public read access for student assets"
  ON storage.objects
  FOR SELECT
  USING (bucket_id = 'student-assets');

DROP POLICY IF EXISTS "Users can upload into their own asset folder" ON storage.objects;
CREATE POLICY "Users can upload into their own asset folder"
  ON storage.objects
  FOR INSERT
  WITH CHECK (
    bucket_id = 'student-assets'
    AND auth.role() = 'authenticated'
    AND auth.uid()::text = (storage.foldername(name))[1]
  );

DROP POLICY IF EXISTS "Users can update their own assets" ON storage.objects;
CREATE POLICY "Users can update their own assets"
  ON storage.objects
  FOR UPDATE
  USING (
    bucket_id = 'student-assets'
    AND auth.uid()::text = (storage.foldername(name))[1]
  );

DROP POLICY IF EXISTS "Users can delete their own assets" ON storage.objects;
CREATE POLICY "Users can delete their own assets"
  ON storage.objects
  FOR DELETE
  USING (
    bucket_id = 'student-assets'
    AND auth.uid()::text = (storage.foldername(name))[1]
  );
