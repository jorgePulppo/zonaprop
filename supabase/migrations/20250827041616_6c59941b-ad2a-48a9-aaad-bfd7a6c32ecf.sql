-- Create zp_sync schema and core tables
create schema if not exists zp_sync;

-- 1) Sync lock table
create table if not exists zp_sync.sync_lock (
  id uuid primary key,
  is_locked boolean not null default false,
  locked_at timestamptz,
  locked_by text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Trigger to maintain updated_at
create or replace function public.update_updated_at_column()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_sync_lock_updated_at on zp_sync.sync_lock;
create trigger trg_sync_lock_updated_at
before update on zp_sync.sync_lock
for each row execute function public.update_updated_at_column();

-- Seed single lock row if missing
insert into zp_sync.sync_lock (id, is_locked)
values ('00000000-0000-0000-0000-000000000001', false)
on conflict (id) do nothing;

-- 2) Sync runs table
create table if not exists zp_sync.sync_runs (
  id uuid primary key,
  status text not null,
  dry_run boolean not null default false,
  total_processed integer not null default 0,
  metrics_json jsonb,
  error_message text,
  started_at timestamptz not null default now(),
  ended_at timestamptz
);

-- 3) Staging properties table (minimal fields for initial import)
create table if not exists zp_sync.stage_properties (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null,
  external_id text not null,
  source text not null,
  data_json jsonb not null,
  hash_relevante text,
  title text,
  description text,
  price numeric,
  currency text default 'ARS',
  operation_type text,
  property_type text,
  publish_on_portals boolean default false,
  status_last text,
  finished_at timestamptz,
  address_street text,
  address_apartment text,
  address_floor text,
  address_public_street text,
  address_is_rounded boolean default false,
  city text,
  neighborhood text,
  province text,
  country text default 'Argentina',
  postal_code text,
  suites int,
  bathrooms int,
  toilettes int,
  spaces int,
  parkings int,
  roofed_surface numeric,
  semiroofed_surface numeric,
  unroofed_surface numeric,
  total_surface numeric,
  year_build int,
  condition text,
  orientation text,
  agent_email text,
  internal_id text,
  pulppo_created_at timestamptz,
  pulppo_updated_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_stage_properties_run on zp_sync.stage_properties(run_id);
create index if not exists idx_stage_properties_external on zp_sync.stage_properties(external_id);
