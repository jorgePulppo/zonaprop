-- ============================================
-- EMERGENCY DATABASE SETUP
-- Execute this directly in Supabase SQL Editor
-- ============================================

-- Create schema
CREATE SCHEMA IF NOT EXISTS zp_sync;

-- Enable extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- Basic properties table
CREATE TABLE IF NOT EXISTS zp_sync.properties (
    id SERIAL PRIMARY KEY,
    external_id TEXT NOT NULL,
    source TEXT DEFAULT 'pulppo',
    data_json JSONB,
    hash_relevante TEXT,
    title TEXT,
    description TEXT,
    price NUMERIC,
    currency TEXT DEFAULT 'ARS',
    operation_type TEXT,
    property_type TEXT,
    city TEXT,
    neighborhood TEXT,
    province TEXT,
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW(),
    UNIQUE(external_id, source)
);

-- Staging tables (auto-cleanup)
CREATE TABLE IF NOT EXISTS zp_sync.stage_properties (
    id SERIAL PRIMARY KEY,
    run_id UUID NOT NULL,
    external_id TEXT NOT NULL,
    source TEXT DEFAULT 'pulppo',
    data_json JSONB,
    hash_relevante TEXT,
    title TEXT,
    description TEXT,
    price NUMERIC,
    currency TEXT,
    operation_type TEXT,
    property_type TEXT,
    city TEXT,
    neighborhood TEXT,
    province TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Media tables
CREATE TABLE IF NOT EXISTS zp_sync.media (
    id SERIAL PRIMARY KEY,
    property_id INTEGER REFERENCES zp_sync.properties(id),
    media_type TEXT,
    url TEXT NOT NULL,
    url_hash TEXT,
    order_index INTEGER DEFAULT 0,
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS zp_sync.stage_media (
    id SERIAL PRIMARY KEY,
    run_id UUID NOT NULL,
    external_property_id TEXT NOT NULL,
    media_type TEXT,
    url TEXT NOT NULL,
    order_index INTEGER DEFAULT 0,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Tasks table
CREATE TABLE IF NOT EXISTS zp_sync.tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    property_id TEXT NOT NULL,
    type TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'PENDING',
    priority_score INTEGER DEFAULT 5,
    metadata_json JSONB,
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);

-- Sync logs
CREATE TABLE IF NOT EXISTS zp_sync.sync_logs (
    id SERIAL PRIMARY KEY,
    sync_timestamp TIMESTAMP DEFAULT NOW(),
    status TEXT,
    sync_duration_ms INTEGER,
    total_properties_fetched INTEGER DEFAULT 0,
    new_properties INTEGER DEFAULT 0,
    updated_properties INTEGER DEFAULT 0,
    error_message TEXT
);

-- Sync lock
CREATE TABLE IF NOT EXISTS zp_sync.sync_lock (
    id INTEGER PRIMARY KEY DEFAULT 1,
    is_locked BOOLEAN DEFAULT false,
    locked_at TIMESTAMP,
    run_id UUID,
    CONSTRAINT single_row CHECK (id = 1)
);

-- Insert initial lock
INSERT INTO zp_sync.sync_lock (id, is_locked) VALUES (1, false) ON CONFLICT DO NOTHING;

-- Basic RPC functions for staging
CREATE OR REPLACE FUNCTION zp_sync.zp_stage_properties_insert(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
AS $$
DECLARE
  inserted_count integer;
BEGIN
  INSERT INTO zp_sync.stage_properties (
    run_id, external_id, source, data_json, hash_relevante,
    title, description, price, currency, operation_type, property_type,
    city, neighborhood, province, created_at
  )
  SELECT 
    (row_data->>'run_id')::uuid,
    (row_data->>'external_id')::text,
    COALESCE((row_data->>'source')::text, 'pulppo'),
    (row_data->'data_json')::jsonb,
    (row_data->>'hash_relevante')::text,
    (row_data->>'title')::text,
    (row_data->>'description')::text,
    (row_data->>'price')::numeric,
    (row_data->>'currency')::text,
    (row_data->>'operation_type')::text,
    (row_data->>'property_type')::text,
    (row_data->>'city')::text,
    (row_data->>'neighborhood')::text,
    (row_data->>'province')::text,
    now()
  FROM jsonb_array_elements(p_rows) AS row_data;
  
  GET DIAGNOSTICS inserted_count = ROW_COUNT;
  RETURN inserted_count;
END;
$$;

-- Lock functions
CREATE OR REPLACE FUNCTION zp_sync.zp_lock_acquire(p_force boolean DEFAULT false)
RETURNS jsonb
LANGUAGE plpgsql
AS $$
DECLARE
  current_lock RECORD;
  new_run_id UUID;
BEGIN
  new_run_id := gen_random_uuid();
  
  SELECT * INTO current_lock FROM zp_sync.sync_lock WHERE id = 1 FOR UPDATE;
  
  IF current_lock.is_locked = true AND p_force = false THEN
    RETURN jsonb_build_object('success', false, 'message', 'Already locked');
  END IF;
  
  UPDATE zp_sync.sync_lock 
  SET is_locked = true, locked_at = now(), run_id = new_run_id 
  WHERE id = 1;
  
  RETURN jsonb_build_object('success', true, 'run_id', new_run_id);
END;
$$;

CREATE OR REPLACE FUNCTION zp_sync.zp_lock_release()
RETURNS jsonb
LANGUAGE plpgsql
AS $$
BEGIN
  UPDATE zp_sync.sync_lock 
  SET is_locked = false, locked_at = NULL, run_id = NULL 
  WHERE id = 1;
  
  RETURN jsonb_build_object('success', true);
END;
$$;

-- Public views
CREATE OR REPLACE VIEW public.sync_logs AS SELECT * FROM zp_sync.sync_logs;
CREATE OR REPLACE VIEW public.tasks AS SELECT * FROM zp_sync.tasks;

-- Permissions
GRANT USAGE ON SCHEMA zp_sync TO anon, authenticated;
GRANT SELECT ON ALL TABLES IN SCHEMA zp_sync TO anon, authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA zp_sync TO service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA zp_sync TO service_role;
GRANT SELECT ON public.sync_logs TO anon, authenticated;
GRANT SELECT ON public.tasks TO anon, authenticated;