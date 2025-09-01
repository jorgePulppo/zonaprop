-- FASE 0: Crear nuevo esquema zp_sync y tablas básicas
-- Esquema dedicado para sincronización Pulppo -> Zonaprop

CREATE SCHEMA IF NOT EXISTS zp_sync;

-- Tabla para diccionario de campos (labels y descripciones para UI)
CREATE TABLE zp_sync.field_dictionary (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  field_name TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  description TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Tabla para lock de sincronización (evitar corridas simultáneas)
CREATE TABLE zp_sync.sync_lock (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  is_locked BOOLEAN NOT NULL DEFAULT false,
  locked_at TIMESTAMP WITH TIME ZONE,
  locked_by TEXT,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Insertar registro único para el lock
INSERT INTO zp_sync.sync_lock (id, is_locked) VALUES ('00000000-0000-0000-0000-000000000001', false);

-- Tabla para historial de corridas de sincronización
CREATE TABLE zp_sync.sync_runs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  started_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  ended_at TIMESTAMP WITH TIME ZONE,
  status TEXT NOT NULL DEFAULT 'RUNNING' CHECK (status IN ('RUNNING', 'COMPLETED', 'FAILED', 'CANCELLED')),
  metrics_json JSONB DEFAULT '{}',
  error_message TEXT,
  dry_run BOOLEAN NOT NULL DEFAULT false,
  total_processed INTEGER DEFAULT 0,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Tabla básica de inmobiliarias
CREATE TABLE zp_sync.agencies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  external_id TEXT,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

-- Tabla básica de propiedades (preparación para siguientes fases)
CREATE TABLE zp_sync.properties (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  external_id TEXT NOT NULL, -- properties._id desde Pulppo
  source TEXT NOT NULL DEFAULT 'pulppo',
  agency_id UUID REFERENCES zp_sync.agencies(id),
  data_json JSONB NOT NULL, -- JSON completo desde Pulppo
  hash_relevante TEXT, -- Hash de campos relevantes para detectar cambios
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  
  -- Constraint de unicidad por fuente y ID externo
  UNIQUE(source, external_id)
);

-- Índices para performance
CREATE INDEX idx_zp_sync_properties_external_id ON zp_sync.properties(external_id);
CREATE INDEX idx_zp_sync_properties_agency_id ON zp_sync.properties(agency_id);
CREATE INDEX idx_zp_sync_properties_updated_at ON zp_sync.properties(updated_at);
CREATE INDEX idx_zp_sync_sync_runs_started_at ON zp_sync.sync_runs(started_at);

-- Función para actualizar updated_at
CREATE OR REPLACE FUNCTION zp_sync.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Triggers para updated_at
CREATE TRIGGER update_agencies_updated_at
  BEFORE UPDATE ON zp_sync.agencies
  FOR EACH ROW
  EXECUTE FUNCTION zp_sync.update_updated_at_column();

CREATE TRIGGER update_properties_updated_at
  BEFORE UPDATE ON zp_sync.properties
  FOR EACH ROW
  EXECUTE FUNCTION zp_sync.update_updated_at_column();

CREATE TRIGGER update_sync_lock_updated_at
  BEFORE UPDATE ON zp_sync.sync_lock
  FOR EACH ROW
  EXECUTE FUNCTION zp_sync.update_updated_at_column();