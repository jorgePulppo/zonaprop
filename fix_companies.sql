-- Script corregido para poblar companies correctamente
-- Ejecutar este script en el SQL Editor de Supabase

-- 1. Limpiar tabla companies si ya existe
DELETE FROM zp_sync.companies;

-- 2. Ver qué nombres diferentes existen realmente
SELECT 
  data_json->'company'->>'name' as company_name,
  COUNT(*) as property_count
FROM zp_sync.properties 
WHERE data_json->'company'->>'name' IS NOT NULL 
  AND data_json->'company'->>'name' != ''
  AND TRIM(data_json->'company'->>'name') != ''
GROUP BY data_json->'company'->>'name'
ORDER BY property_count DESC;

-- 3. Insertar nombres únicos con mejor filtrado
INSERT INTO zp_sync.companies (name)
SELECT DISTINCT 
  TRIM(data_json->'company'->>'name') as company_name
FROM zp_sync.properties 
WHERE data_json->'company'->>'name' IS NOT NULL 
  AND data_json->'company'->>'name' != ''
  AND TRIM(data_json->'company'->>'name') != ''
  AND LENGTH(TRIM(data_json->'company'->>'name')) > 0
ON CONFLICT (name) DO NOTHING;

-- 4. Mostrar resultado final
SELECT name, COUNT(*) as count FROM zp_sync.companies GROUP BY name ORDER BY name;

-- 5. Total de companies insertadas
SELECT COUNT(*) as total_companies FROM zp_sync.companies;