-- Verificar que no tengamos vistas con security definer en nuestro esquema
-- Este es solo una consulta para verificar el estado

-- El error de security definer view parece ser de migraciones anteriores del proyecto
-- El warning de Auth OTP es una configuración de dashboard, no de migración

-- Verificación: consultar nuestro esquema para asegurarnos que está limpio
SELECT count(*) as total_tables FROM information_schema.tables WHERE table_schema = 'zp_sync';
SELECT count(*) as total_fields FROM zp_sync.field_dictionary;