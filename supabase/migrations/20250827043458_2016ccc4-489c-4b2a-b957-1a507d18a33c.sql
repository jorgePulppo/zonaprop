-- Add sync tracking to final properties table
create table if not exists zp_sync.properties (
  id uuid primary key default gen_random_uuid(),
  external_id text not null,
  source text not null default 'pulppo',
  agency_id uuid,
  data_json jsonb not null,
  hash_relevante text,
  
  -- Normalized searchable fields
  title text,
  description text,
  price numeric,
  currency text default 'ARS',
  operation_type text,
  property_type text,
  publish_on_portals boolean default false,
  status_last text,
  finished_at timestamptz,
  
  -- Address fields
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
  
  -- Property attributes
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
  
  -- Agent info
  agent_email text,
  internal_id text,
  
  -- Pulppo timestamps
  pulppo_created_at timestamptz,
  pulppo_updated_at timestamptz,
  
  -- Sync metadata
  sync_status text not null default 'ACTIVE', -- 'ACTIVE', 'INACTIVE', 'DELETED'
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  
  -- Constraints
  unique(source, external_id)
);

-- Indexes for performance
create index if not exists idx_properties_external_id on zp_sync.properties(external_id);
create index if not exists idx_properties_source on zp_sync.properties(source);
create index if not exists idx_properties_sync_status on zp_sync.properties(sync_status);
create index if not exists idx_properties_last_seen on zp_sync.properties(last_seen_at);

-- Updated merge function with disappearance detection
create or replace function zp_sync.merge_staging_to_final(p_run_id uuid)
returns table(
  new_properties integer,
  updated_properties integer,
  unchanged_properties integer,
  deactivated_properties integer,
  total_processed integer
)
language plpgsql
security definer
set search_path = zp_sync
as $$
declare
  v_new_count integer := 0;
  v_updated_count integer := 0;
  v_unchanged_count integer := 0;
  v_deactivated_count integer := 0;
  v_total_count integer := 0;
begin
  -- Get total from staging
  select count(*)::int into v_total_count from zp_sync.stage_properties where run_id = p_run_id;

  -- 1. Insert new properties (not in final table)
  with new_inserts as (
    insert into zp_sync.properties (
      external_id, source, data_json, hash_relevante,
      title, description, price, currency, operation_type, property_type, publish_on_portals, status_last, finished_at,
      address_street, address_apartment, address_floor, address_public_street, address_is_rounded, city, neighborhood, province, country, postal_code,
      suites, bathrooms, toilettes, spaces, parkings, roofed_surface, semiroofed_surface, unroofed_surface, total_surface, year_build, condition, orientation,
      agent_email, internal_id, pulppo_created_at, pulppo_updated_at, sync_status, last_seen_at
    )
    select 
      s.external_id, s.source, s.data_json, s.hash_relevante,
      s.title, s.description, s.price, s.currency, s.operation_type, s.property_type, s.publish_on_portals, s.status_last, s.finished_at,
      s.address_street, s.address_apartment, s.address_floor, s.address_public_street, s.address_is_rounded, s.city, s.neighborhood, s.province, s.country, s.postal_code,
      s.suites, s.bathrooms, s.toilettes, s.spaces, s.parkings, s.roofed_surface, s.semiroofed_surface, s.unroofed_surface, s.total_surface, s.year_build, s.condition, s.orientation,
      s.agent_email, s.internal_id, s.pulppo_created_at, s.pulppo_updated_at, 'ACTIVE', now()
    from zp_sync.stage_properties s
    where s.run_id = p_run_id
      and not exists (
        select 1 from zp_sync.properties p 
        where p.source = s.source and p.external_id = s.external_id
      )
    returning 1
  )
  select count(*)::int into v_new_count from new_inserts;

  -- 2. Update existing properties (where hash changed)
  with updates as (
    update zp_sync.properties p
    set 
      data_json = s.data_json,
      hash_relevante = s.hash_relevante,
      title = s.title,
      description = s.description,
      price = s.price,
      currency = s.currency,
      operation_type = s.operation_type,
      property_type = s.property_type,
      publish_on_portals = s.publish_on_portals,
      status_last = s.status_last,
      finished_at = s.finished_at,
      address_street = s.address_street,
      address_apartment = s.address_apartment,
      address_floor = s.address_floor,
      address_public_street = s.address_public_street,
      address_is_rounded = s.address_is_rounded,
      city = s.city,
      neighborhood = s.neighborhood,
      province = s.province,
      country = s.country,
      postal_code = s.postal_code,
      suites = s.suites,
      bathrooms = s.bathrooms,
      toilettes = s.toilettes,
      spaces = s.spaces,
      parkings = s.parkings,
      roofed_surface = s.roofed_surface,
      semiroofed_surface = s.semiroofed_surface,
      unroofed_surface = s.unroofed_surface,
      total_surface = s.total_surface,
      year_build = s.year_build,
      condition = s.condition,
      orientation = s.orientation,
      agent_email = s.agent_email,
      internal_id = s.internal_id,
      pulppo_created_at = s.pulppo_created_at,
      pulppo_updated_at = s.pulppo_updated_at,
      sync_status = 'ACTIVE',
      last_seen_at = now(),
      updated_at = now()
    from zp_sync.stage_properties s
    where s.run_id = p_run_id
      and p.source = s.source 
      and p.external_id = s.external_id
      and (p.hash_relevante is null or p.hash_relevante != s.hash_relevante)
    returning 1
  )
  select count(*)::int into v_updated_count from updates;

  -- 3. Mark as seen (unchanged properties)
  with seen_updates as (
    update zp_sync.properties p
    set last_seen_at = now(),
        sync_status = 'ACTIVE'
    from zp_sync.stage_properties s
    where s.run_id = p_run_id
      and p.source = s.source 
      and p.external_id = s.external_id
      and p.hash_relevante is not null 
      and p.hash_relevante = s.hash_relevante
    returning 1
  )
  select count(*)::int into v_unchanged_count from seen_updates;

  -- 4. Deactivate properties not seen in this run (disappeared from source)
  with deactivated as (
    update zp_sync.properties
    set sync_status = 'INACTIVE',
        updated_at = now()
    where source = 'pulppo' 
      and sync_status = 'ACTIVE'
      and last_seen_at < (select min(created_at) from zp_sync.stage_properties where run_id = p_run_id)
    returning 1
  )
  select count(*)::int into v_deactivated_count from deactivated;

  -- Return results
  return query select v_new_count, v_updated_count, v_unchanged_count, v_deactivated_count, v_total_count;
end;
$$;