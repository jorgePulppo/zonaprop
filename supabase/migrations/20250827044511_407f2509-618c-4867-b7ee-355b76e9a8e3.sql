-- Create schema and tables for ZP sync locking and runs if missing
create schema if not exists zp_sync;

-- Sync lock table
create table if not exists zp_sync.sync_lock (
  id uuid primary key,
  is_locked boolean not null default false,
  locked_at timestamptz,
  locked_by text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Trigger to maintain updated_at on sync_lock (create only if missing)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE t.tgname = 'trg_sync_lock_updated_at'
      AND n.nspname = 'zp_sync'
      AND c.relname = 'sync_lock'
  ) THEN
    CREATE TRIGGER trg_sync_lock_updated_at
    BEFORE UPDATE ON zp_sync.sync_lock
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
  END IF;
END $$;

-- Ensure the well-known lock row exists
insert into zp_sync.sync_lock (id, is_locked, locked_at, locked_by)
values ('00000000-0000-0000-0000-000000000001', false, null, null)
on conflict (id) do nothing;

-- Sync runs table used by import v2
create table if not exists zp_sync.sync_runs (
  id uuid primary key,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  status text not null default 'RUNNING',
  dry_run boolean not null default false,
  total_processed integer not null default 0,
  metrics_json jsonb,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Indexes for faster queries
create index if not exists idx_sync_runs_status on zp_sync.sync_runs (status);
create index if not exists idx_sync_runs_started_at on zp_sync.sync_runs (started_at desc);

-- Trigger to maintain updated_at on sync_runs (create only if missing)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE t.tgname = 'trg_sync_runs_updated_at'
      AND n.nspname = 'zp_sync'
      AND c.relname = 'sync_runs'
  ) THEN
    CREATE TRIGGER trg_sync_runs_updated_at
    BEFORE UPDATE ON zp_sync.sync_runs
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
  END IF;
END $$;