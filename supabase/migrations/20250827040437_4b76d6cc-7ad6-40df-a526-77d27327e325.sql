-- Enable pgcrypto extension for digest()
create extension if not exists pgcrypto with schema extensions;

-- Update wrapper to include extensions in search_path
create or replace function public.zp_calculate_property_hash(property_data jsonb)
returns text
language plpgsql
stable
security definer
set search_path = zp_sync, extensions, public
as $$
begin
  return zp_sync.calculate_property_hash(property_data);
end;
$$;

-- Lock helpers in public schema
create or replace function public.zp_lock_status()
returns zp_sync.sync_lock
language plpgsql
security definer
set search_path = zp_sync
as $$
declare v_lock zp_sync.sync_lock;
begin
  select * into v_lock from zp_sync.sync_lock where id = '00000000-0000-0000-0000-000000000001';
  return v_lock;
end;
$$;

create or replace function public.zp_lock_acquire(p_locked_by text default 'system')
returns table(success boolean, lock zp_sync.sync_lock)
language plpgsql
security definer
set search_path = zp_sync
as $$
begin
  -- Try to acquire lock atomically
  update zp_sync.sync_lock
    set is_locked = true,
        locked_at = now(),
        locked_by = p_locked_by
  where id = '00000000-0000-0000-0000-000000000001'
    and is_locked = false
  returning true, zp_sync.sync_lock.* into success, lock;

  if not found then
    -- Already locked, return current state
    select false, l.* into success, lock
    from zp_sync.sync_lock l
    where id = '00000000-0000-0000-0000-000000000001';
  end if;
  return;
end;
$$;

create or replace function public.zp_lock_release()
returns zp_sync.sync_lock
language plpgsql
security definer
set search_path = zp_sync
as $$
declare v_lock zp_sync.sync_lock;
begin
  update zp_sync.sync_lock
    set is_locked = false,
        locked_at = null,
        locked_by = null
  where id = '00000000-0000-0000-0000-000000000001'
  returning * into v_lock;
  return v_lock;
end;
$$;

-- Staging helpers
create or replace function public.zp_stage_properties_count()
returns integer
language plpgsql
security definer
set search_path = zp_sync
as $$
declare v_count integer;
begin
  select count(*)::int into v_count from zp_sync.stage_properties;
  return v_count;
end;
$$;

create or replace function public.zp_stage_properties_insert(p_records jsonb)
returns integer
language plpgsql
security definer
set search_path = zp_sync
as $$
declare v_count integer;
begin
  insert into zp_sync.stage_properties (
    run_id, external_id, source, data_json, hash_relevante,
    title, description, price, currency, operation_type, property_type, publish_on_portals, status_last, finished_at,
    address_street, address_apartment, address_floor, address_public_street, address_is_rounded, city, neighborhood, province, country, postal_code,
    suites, bathrooms, toilettes, spaces, parkings, roofed_surface, semiroofed_surface, unroofed_surface, total_surface, year_build, condition, orientation,
    agent_email, internal_id, pulppo_created_at, pulppo_updated_at
  )
  select
    (rec->>'run_id')::uuid, rec->>'external_id', rec->>'source', (rec->'data_json')::jsonb, nullif(rec->>'hash_relevante',''),
    nullif(rec->>'title',''), nullif(rec->>'description',''), (rec->>'price')::numeric, nullif(rec->>'currency',''), nullif(rec->>'operation_type',''), nullif(rec->>'property_type',''),
    coalesce((rec->>'publish_on_portals')::boolean, false), nullif(rec->>'status_last',''), (rec->>'finished_at')::timestamptz,
    nullif(rec->>'address_street',''), nullif(rec->>'address_apartment',''), nullif(rec->>'address_floor',''), nullif(rec->>'address_public_street',''), coalesce((rec->>'address_is_rounded')::boolean, false),
    nullif(rec->>'city',''), nullif(rec->>'neighborhood',''), nullif(rec->>'province',''), coalesce(nullif(rec->>'country',''), 'Argentina'), nullif(rec->>'postal_code',''),
    (rec->>'suites')::int, (rec->>'bathrooms')::int, (rec->>'toilettes')::int, (rec->>'spaces')::int, (rec->>'parkings')::int,
    (rec->>'roofed_surface')::numeric, (rec->>'semiroofed_surface')::numeric, (rec->>'unroofed_surface')::numeric, (rec->>'total_surface')::numeric, (rec->>'year_build')::int, nullif(rec->>'condition',''), nullif(rec->>'orientation',''),
    nullif(rec->>'agent_email',''), nullif(rec->>'internal_id',''), (rec->>'pulppo_created_at')::timestamptz, (rec->>'pulppo_updated_at')::timestamptz
  from jsonb_array_elements(p_records) as rec;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- Sync run helpers
create or replace function public.zp_sync_run_start(p_id uuid, p_status text, p_dry_run boolean, p_metrics_json jsonb)
returns zp_sync.sync_runs
language plpgsql
security definer
set search_path = zp_sync
as $$
declare v_run zp_sync.sync_runs;
begin
  insert into zp_sync.sync_runs (id, status, dry_run, metrics_json)
  values (p_id, p_status, p_dry_run, p_metrics_json)
  returning * into v_run;
  return v_run;
end;
$$;

create or replace function public.zp_sync_run_update(p_id uuid, p_status text, p_total_processed integer, p_metrics_json jsonb, p_error_message text, p_end boolean default true)
returns zp_sync.sync_runs
language plpgsql
security definer
set search_path = zp_sync
as $$
declare v_run zp_sync.sync_runs;
begin
  update zp_sync.sync_runs
  set status = coalesce(p_status, status),
      total_processed = coalesce(p_total_processed, total_processed),
      metrics_json = coalesce(p_metrics_json, metrics_json),
      ended_at = case when p_end then now() else ended_at end,
      error_message = p_error_message
  where id = p_id
  returning * into v_run;
  return v_run;
end;
$$;