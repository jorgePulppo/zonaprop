-- Script para debuggear la estructura de datos de companies
-- Ejecutar este script en el SQL Editor de Supabase

-- 1. Ver estructura de data_json en properties (primeras 5)
SELECT 
  id,
  data_json->'company' as company_object,
  data_json->'company'->>'name' as company_name_path1,
  data_json->>'Company: Name' as company_name_path2,
  jsonb_pretty(data_json) as full_json
FROM zp_sync.properties 
WHERE data_json IS NOT NULL
LIMIT 5;

-- 2. Contar total de properties con data_json
SELECT COUNT(*) as total_properties_with_json
FROM zp_sync.properties 
WHERE data_json IS NOT NULL;

-- 3. Ver todas las keys del primer nivel de data_json
SELECT DISTINCT jsonb_object_keys(data_json) as json_keys
FROM zp_sync.properties 
WHERE data_json IS NOT NULL
LIMIT 20;

-- 4. Buscar diferentes patterns de company
SELECT 
  data_json->'company'->>'name' as path1,
  data_json->>'Company: Name' as path2,
  data_json->>'company' as path3,
  data_json->>'companyName' as path4
FROM zp_sync.properties 
WHERE data_json IS NOT NULL
  AND (
    data_json->'company'->>'name' IS NOT NULL OR
    data_json->>'Company: Name' IS NOT NULL OR
    data_json->>'company' IS NOT NULL OR
    data_json->>'companyName' IS NOT NULL
  )
LIMIT 10;