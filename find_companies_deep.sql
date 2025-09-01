-- Script exhaustivo para encontrar dónde están los nombres de companies
-- Ejecutar este script en el SQL Editor de Supabase

-- 1. Contar total de properties con data_json no nulo
SELECT COUNT(*) as total_properties_with_json FROM zp_sync.properties WHERE data_json IS NOT NULL;

-- 2. Ver un ejemplo completo de data_json (first 1000 chars)
SELECT 
  id,
  LEFT(data_json::text, 1000) as json_sample
FROM zp_sync.properties 
WHERE data_json IS NOT NULL
LIMIT 3;

-- 3. Buscar todas las keys que contengan "company" o "Company"
SELECT DISTINCT 
  key as json_key,
  COUNT(*) as occurrences
FROM zp_sync.properties, 
     jsonb_each_text(data_json) as kv(key, value)
WHERE data_json IS NOT NULL
  AND (
    LOWER(key) LIKE '%company%' OR 
    LOWER(key) LIKE '%inmobiliaria%' OR
    LOWER(key) LIKE '%agency%' OR
    LOWER(key) LIKE '%broker%'
  )
GROUP BY key
ORDER BY occurrences DESC;

-- 4. Buscar values que contengan nombres típicos de inmobiliarias
SELECT DISTINCT 
  key as json_key,
  value as company_value,
  COUNT(*) as count
FROM zp_sync.properties, 
     jsonb_each_text(data_json) as kv(key, value)
WHERE data_json IS NOT NULL
  AND (
    value ILIKE '%inmobiliaria%' OR
    value ILIKE '%propiedades%' OR
    value ILIKE '%remax%' OR
    value ILIKE '%century%' OR
    value ILIKE '%coldwell%' OR
    LENGTH(value) BETWEEN 5 AND 50
  )
GROUP BY key, value
ORDER BY count DESC
LIMIT 20;

-- 5. Intentar diferentes paths comunes
SELECT 
  COUNT(CASE WHEN data_json->'company'->>'name' IS NOT NULL THEN 1 END) as path_company_name,
  COUNT(CASE WHEN data_json->>'Company: Name' IS NOT NULL THEN 1 END) as path_company_colon,
  COUNT(CASE WHEN data_json->>'company' IS NOT NULL THEN 1 END) as path_company_direct,
  COUNT(CASE WHEN data_json->>'companyName' IS NOT NULL THEN 1 END) as path_companyName,
  COUNT(CASE WHEN data_json->>'agency' IS NOT NULL THEN 1 END) as path_agency,
  COUNT(CASE WHEN data_json->>'broker' IS NOT NULL THEN 1 END) as path_broker
FROM zp_sync.properties 
WHERE data_json IS NOT NULL;