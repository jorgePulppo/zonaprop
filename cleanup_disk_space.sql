-- Limpieza de espacio en disco - EJECUTAR CON CUIDADO
-- Recomendado ejecutar una query a la vez y verificar el espacio liberado

-- 1. LIMPIEZA MÁS AGRESIVA - staging_properties (probablemente el mayor problema)
-- Eliminar todas las staging_properties excepto las del último día
DELETE FROM zp_sync.staging_properties 
WHERE created_at < NOW() - INTERVAL '1 day';

-- Verificar cuánto espacio liberamos
SELECT COUNT(*) as remaining_staging_properties FROM zp_sync.staging_properties;

-- 2. LIMPIEZA DE SYNC LOGS ANTIGUOS
-- Eliminar logs de más de 7 días (mantener solo la semana reciente)
DELETE FROM zp_sync.sync_logs 
WHERE sync_timestamp < NOW() - INTERVAL '7 days';

-- 3. LIMPIEZA DE TAREAS COMPLETADAS ANTIGUAS
-- Eliminar tareas DONE de más de 3 días
DELETE FROM zp_sync.tasks 
WHERE status = 'DONE' 
  AND updated_at < NOW() - INTERVAL '3 days';

-- 4. LIMPIEZA DE PROPERTY CHANGES ANTIGUOS (si existe la tabla)
-- Eliminar cambios de propiedades de más de 7 días
DELETE FROM zp_sync.property_changes 
WHERE created_at < NOW() - INTERVAL '7 days';

-- 5. VACUUM FULL para recuperar espacio físico (CUIDADO: puede tomar tiempo)
-- Ejecutar solo si las anteriores no liberan suficiente espacio
-- VACUUM FULL zp_sync.staging_properties;
-- VACUUM FULL zp_sync.sync_logs;
-- VACUUM FULL zp_sync.properties;

-- 6. Verificación final del espacio liberado
SELECT 
    schemaname,
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) as size_after_cleanup
FROM pg_tables 
WHERE schemaname = 'zp_sync'
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;

-- 7. Si aún necesitas más espacio, considera esto:
-- SOLO si es absolutamente necesario - eliminar properties muy antiguas
-- DELETE FROM zp_sync.properties 
-- WHERE updated_at < NOW() - INTERVAL '30 days'
--   AND sync_status = 'INACTIVE';

-- 8. Reporte final
SELECT 
    'Cleanup completed' as status,
    NOW() as timestamp,
    (SELECT COUNT(*) FROM zp_sync.staging_properties) as staging_properties_remaining,
    (SELECT COUNT(*) FROM zp_sync.sync_logs) as sync_logs_remaining,
    (SELECT COUNT(*) FROM zp_sync.tasks WHERE status = 'DONE') as done_tasks_remaining;