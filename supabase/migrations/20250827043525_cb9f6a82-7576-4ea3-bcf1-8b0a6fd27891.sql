-- Create final properties table with sync tracking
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
  sync_status text not null default 'ACTIVE',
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