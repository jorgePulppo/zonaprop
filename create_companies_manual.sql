-- Script manual para crear la tabla companies y poblarla
-- Ejecutar este script en el SQL Editor de Supabase

-- 1. Crear tabla companies
CREATE TABLE IF NOT EXISTS zp_sync.companies (
  id SERIAL PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Crear índice para búsquedas rápidas
CREATE INDEX IF NOT EXISTS idx_companies_name ON zp_sync.companies(name);

-- 3. Poblar con nombres únicos de inmobiliarias existentes
INSERT INTO zp_sync.companies (name)
SELECT DISTINCT (data_json->'company'->>'name') as company_name
FROM zp_sync.properties 
WHERE data_json->'company'->>'name' IS NOT NULL 
  AND data_json->'company'->>'name' != ''
  AND TRIM(data_json->'company'->>'name') != ''
ON CONFLICT (name) DO NOTHING;

-- 4. Crear función optimizada para obtener companies
CREATE OR REPLACE FUNCTION public.zp_get_companies_from_table()
RETURNS text[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  companies_array text[];
BEGIN
  SELECT ARRAY(
    SELECT name
    FROM companies 
    ORDER BY name
  ) INTO companies_array;
  
  RETURN companies_array;
END;
$function$;

-- 5. Crear función para sincronizar nuevas companies en el futuro
CREATE OR REPLACE FUNCTION public.zp_sync_companies()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  inserted_count INTEGER;
BEGIN
  INSERT INTO companies (name)
  SELECT DISTINCT (data_json->'company'->>'name') as company_name
  FROM properties 
  WHERE data_json->'company'->>'name' IS NOT NULL 
    AND data_json->'company'->>'name' != ''
    AND TRIM(data_json->'company'->>'name') != ''
    AND NOT EXISTS (
      SELECT 1 FROM companies c 
      WHERE c.name = (data_json->'company'->>'name')
    )
  ON CONFLICT (name) DO NOTHING;
  
  GET DIAGNOSTICS inserted_count = ROW_COUNT;
  RETURN inserted_count;
END;
$function$;

-- 6. Mostrar cuántas companies se insertaron
SELECT COUNT(*) as total_companies FROM zp_sync.companies;