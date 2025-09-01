-- Verificar estructura actual de la tabla portal_links
-- Ejecutar en SQL Editor para ver qué columnas existen

-- 1. Ver estructura de la tabla portal_links
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns 
WHERE table_schema = 'zp_sync' 
  AND table_name = 'portal_links'
ORDER BY ordinal_position;

-- 2. Si la tabla no existe, veremos si hay alguna tabla similar
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'zp_sync' 
  AND table_name LIKE '%portal%' OR table_name LIKE '%link%';

-- 3. Ver todas las tablas en zp_sync
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'zp_sync' 
ORDER BY table_name;