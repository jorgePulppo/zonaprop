-- FASE 1: Modelo de datos completo + Sistema de hash + Staging tables

-- Expandir tabla properties con campos de negocio completos
ALTER TABLE zp_sync.properties 
ADD COLUMN title TEXT,
ADD COLUMN description TEXT,
ADD COLUMN price NUMERIC,
ADD COLUMN currency TEXT DEFAULT 'ARS',
ADD COLUMN operation_type TEXT, -- sale/rent
ADD COLUMN property_type TEXT,
ADD COLUMN publish_on_portals BOOLEAN DEFAULT false,
ADD COLUMN status_last TEXT,
ADD COLUMN finished_at TIMESTAMP WITH TIME ZONE,

-- Ubicación detallada
ADD COLUMN address_street TEXT,
ADD COLUMN address_apartment TEXT,
ADD COLUMN address_floor TEXT,
ADD COLUMN address_public_street TEXT,
ADD COLUMN address_is_rounded BOOLEAN DEFAULT false,
ADD COLUMN city TEXT,
ADD COLUMN neighborhood TEXT,
ADD COLUMN province TEXT,
ADD COLUMN country TEXT DEFAULT 'Argentina',
ADD COLUMN postal_code TEXT,

-- Atributos de propiedad
ADD COLUMN suites INTEGER,
ADD COLUMN bathrooms INTEGER,
ADD COLUMN toilettes INTEGER,
ADD COLUMN spaces INTEGER,
ADD COLUMN parkings INTEGER,
ADD COLUMN roofed_surface NUMERIC,
ADD COLUMN semiroofed_surface NUMERIC,
ADD COLUMN unroofed_surface NUMERIC,
ADD COLUMN total_surface NUMERIC,
ADD COLUMN year_build INTEGER,
ADD COLUMN condition TEXT,
ADD COLUMN orientation TEXT,

-- Campos de control
ADD COLUMN agent_email TEXT,
ADD COLUMN internal_id TEXT,

-- Timestamps de Pulppo
ADD COLUMN pulppo_created_at TIMESTAMP WITH TIME ZONE,
ADD COLUMN pulppo_updated_at TIMESTAMP WITH TIME ZONE;

-- Crear tabla para medios de propiedades
CREATE TABLE zp_sync.property_media (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id UUID NOT NULL REFERENCES zp_sync.properties(id) ON DELETE CASCADE,
  media_type TEXT NOT NULL CHECK (media_type IN ('watermark_image', 'video', 'virtual_tour', 'blueprint', 'picture')),
  url TEXT NOT NULL,
  order_index INTEGER DEFAULT 0,
  is_blueprint_heuristic BOOLEAN DEFAULT false,
  metadata_json JSONB DEFAULT '{}',
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Crear tabla para enlaces de portales
CREATE TABLE zp_sync.portal_links (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id UUID NOT NULL REFERENCES zp_sync.properties(id) ON DELETE CASCADE,
  portal_name TEXT NOT NULL DEFAULT 'zonaprop',
  portal_url TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  
  UNIQUE(property_id, portal_name)
);

-- Crear tablas staging para importación por lotes
CREATE TABLE zp_sync.stage_properties (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  run_id UUID NOT NULL,
  external_id TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT 'pulppo',
  data_json JSONB NOT NULL,
  hash_relevante TEXT,
  
  -- Campos normalizados (mismo schema que properties)
  title TEXT,
  description TEXT,
  price NUMERIC,
  currency TEXT,
  operation_type TEXT,
  property_type TEXT,
  publish_on_portals BOOLEAN,
  status_last TEXT,
  finished_at TIMESTAMP WITH TIME ZONE,
  address_street TEXT,
  address_apartment TEXT,
  address_floor TEXT,
  address_public_street TEXT,
  address_is_rounded BOOLEAN,
  city TEXT,
  neighborhood TEXT,
  province TEXT,
  country TEXT,
  postal_code TEXT,
  suites INTEGER,
  bathrooms INTEGER,
  toilettes INTEGER,
  spaces INTEGER,
  parkings INTEGER,
  roofed_surface NUMERIC,
  semiroofed_surface NUMERIC,
  unroofed_surface NUMERIC,
  total_surface NUMERIC,
  year_build INTEGER,
  condition TEXT,
  orientation TEXT,
  agent_email TEXT,
  internal_id TEXT,
  pulppo_created_at TIMESTAMP WITH TIME ZONE,
  pulppo_updated_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

CREATE TABLE zp_sync.stage_media (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  run_id UUID NOT NULL,
  external_property_id TEXT NOT NULL,
  media_type TEXT NOT NULL,
  url TEXT NOT NULL,
  order_index INTEGER DEFAULT 0,
  is_blueprint_heuristic BOOLEAN DEFAULT false,
  metadata_json JSONB DEFAULT '{}',
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Índices para performance
CREATE INDEX idx_zp_sync_properties_source_external_id ON zp_sync.properties(source, external_id);
CREATE INDEX idx_zp_sync_properties_hash ON zp_sync.properties(hash_relevante);
CREATE INDEX idx_zp_sync_properties_publish ON zp_sync.properties(publish_on_portals);
CREATE INDEX idx_zp_sync_properties_status ON zp_sync.properties(status_last);

CREATE INDEX idx_zp_sync_property_media_property_id ON zp_sync.property_media(property_id);
CREATE INDEX idx_zp_sync_property_media_type ON zp_sync.property_media(media_type);

CREATE INDEX idx_zp_sync_portal_links_property_id ON zp_sync.portal_links(property_id);

CREATE INDEX idx_zp_sync_stage_properties_run_id ON zp_sync.stage_properties(run_id);
CREATE INDEX idx_zp_sync_stage_properties_external_id ON zp_sync.stage_properties(external_id);
CREATE INDEX idx_zp_sync_stage_media_run_id ON zp_sync.stage_media(run_id);

-- Triggers para updated_at
CREATE TRIGGER update_property_media_updated_at
  BEFORE UPDATE ON zp_sync.property_media
  FOR EACH ROW
  EXECUTE FUNCTION zp_sync.update_updated_at_column();

CREATE TRIGGER update_portal_links_updated_at
  BEFORE UPDATE ON zp_sync.portal_links
  FOR EACH ROW
  EXECUTE FUNCTION zp_sync.update_updated_at_column();