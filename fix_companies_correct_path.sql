-- Script corregido con el path correcto: 'Company: Name'
-- Ejecutar este script en el SQL Editor de Supabase

-- 1. Limpiar tabla companies
DELETE FROM zp_sync.companies;

-- 2. Ver qué nombres diferentes existen con el path correcto
SELECT 
  data_json->>'Company: Name' as company_name,
  COUNT(*) as property_count
FROM zp_sync.properties 
WHERE data_json->>'Company: Name' IS NOT NULL 
  AND data_json->>'Company: Name' != ''
  AND TRIM(data_json->>'Company: Name') != ''
GROUP BY data_json->>'Company: Name'
ORDER BY property_count DESC;

-- 3. Insertar nombres únicos con el path correcto
INSERT INTO zp_sync.companies (name)
SELECT DISTINCT 
  TRIM(data_json->>'Company: Name') as company_name
FROM zp_sync.properties 
WHERE data_json->>'Company: Name' IS NOT NULL 
  AND data_json->>'Company: Name' != ''
  AND TRIM(data_json->>'Company: Name') != ''
  AND LENGTH(TRIM(data_json->>'Company: Name')) > 0
ON CONFLICT (name) DO NOTHING;

-- 4. Ver resultado final
SELECT COUNT(*) as total_companies FROM zp_sync.companies;

-- 5. Listar todas las companies insertadas
SELECT name FROM zp_sync.companies ORDER BY name;