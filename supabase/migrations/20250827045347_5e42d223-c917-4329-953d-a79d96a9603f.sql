-- Public wrapper RPCs to safely operate on zp_sync schema via REST
-- Uses SECURITY DEFINER and search_path to access zp_sync tables

-- Constants
DO $$ BEGIN IF NOT EXISTS (
  SELECT 1 FROM pg_namespace WHERE nspname = 'zp_sync'
) THEN
  EXECUTE 'CREATE SCHEMA zp_sync';
END IF; END $$;

-- Ensure lock table exists
CREATE TABLE IF NOT EXISTS zp_sync.sync_lock (
  id uuid PRIMARY KEY,
  is_locked boolean NOT NULL DEFAULT false,
  locked_at timestamptz,
  locked_by text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Helper: updated_at trigger
DO $$ BEGIN IF NOT EXISTS (
  SELECT 1 FROM pg_trigger t
  JOIN pg_class c ON c.oid = t.tgrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE t.tgname = 'trg_sync_lock_updated_at' AND n.nspname = 'zp_sync' AND c.relname = 'sync_lock'
) THEN
  CREATE TRIGGER trg_sync_lock_updated_at
  BEFORE UPDATE ON zp_sync.sync_lock
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
END IF; END $$;

-- Lock status RPC
CREATE OR REPLACE FUNCTION public.zp_sync_lock_status()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  lock_row zp_sync.sync_lock;
  LOCK_ID uuid := '00000000-0000-0000-0000-000000000001';
BEGIN
  INSERT INTO sync_lock (id, is_locked, locked_at, locked_by)
  VALUES (LOCK_ID, false, NULL, NULL)
  ON CONFLICT (id) DO NOTHING;

  SELECT * INTO lock_row FROM sync_lock WHERE id = LOCK_ID;
  RETURN jsonb_build_object('success', true, 'lock', to_jsonb(lock_row));
END; $$;

-- Lock acquire RPC
CREATE OR REPLACE FUNCTION public.zp_sync_lock_acquire(p_locked_by text DEFAULT 'system')
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  lock_row zp_sync.sync_lock;
  LOCK_ID uuid := '00000000-0000-0000-0000-000000000001';
BEGIN
  INSERT INTO sync_lock (id, is_locked, locked_at, locked_by)
  VALUES (LOCK_ID, false, NULL, NULL)
  ON CONFLICT (id) DO NOTHING;

  -- Try to acquire
  UPDATE sync_lock
  SET is_locked = true, locked_at = now(), locked_by = COALESCE(p_locked_by, 'system')
  WHERE id = LOCK_ID AND is_locked = false
  RETURNING * INTO lock_row;

  IF NOT FOUND THEN
    SELECT * INTO lock_row FROM sync_lock WHERE id = LOCK_ID;
    RETURN jsonb_build_object('success', false, 'locked', true, 'lock', to_jsonb(lock_row), 'message', 'already locked');
  END IF;

  RETURN jsonb_build_object('success', true, 'locked', true, 'lock', to_jsonb(lock_row));
END; $$;

-- Lock release RPC
CREATE OR REPLACE FUNCTION public.zp_sync_lock_release()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  lock_row zp_sync.sync_lock;
  LOCK_ID uuid := '00000000-0000-0000-0000-000000000001';
BEGIN
  INSERT INTO sync_lock (id, is_locked, locked_at, locked_by)
  VALUES (LOCK_ID, false, NULL, NULL)
  ON CONFLICT (id) DO NOTHING;

  UPDATE sync_lock
  SET is_locked = false, locked_at = NULL, locked_by = NULL
  WHERE id = LOCK_ID
  RETURNING * INTO lock_row;

  RETURN jsonb_build_object('success', true, 'locked', false, 'lock', to_jsonb(lock_row));
END; $$;

-- Staging table presence RPC
CREATE OR REPLACE FUNCTION public.zp_sync_has_stage()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog,public'
AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM information_schema.tables 
    WHERE table_schema = 'zp_sync' AND table_name = 'stage_properties'
  );
END; $$;