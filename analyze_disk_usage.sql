-- Análisis de uso de disco en Supabase
-- Ejecutar estas queries para identificar qué está consumiendo espacio

-- 1. Tamaño por esquema
SELECT 
    schemaname,
    pg_size_pretty(sum(pg_total_relation_size(schemaname||'.'||tablename))::bigint) as size,
    count(*) as table_count
FROM pg_tables 
WHERE schemaname NOT IN ('information_schema', 'pg_catalog', 'pg_toast')
GROUP BY schemaname 
ORDER BY sum(pg_total_relation_size(schemaname||'.'||tablename)) DESC;

-- 2. Tamaño por tabla (top 10)
SELECT 
    schemaname,
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) as size,
    pg_total_relation_size(schemaname||'.'||tablename) as size_bytes
FROM pg_tables 
WHERE schemaname NOT IN ('information_schema', 'pg_catalog', 'pg_toast')
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC 
LIMIT 10;

-- 3. Conteo de filas en tablas principales de zp_sync
SELECT 'sync_logs' as table_name, COUNT(*) as row_count FROM zp_sync.sync_logs
UNION ALL
SELECT 'properties' as table_name, COUNT(*) as row_count FROM zp_sync.properties
UNION ALL
SELECT 'staging_properties' as table_name, COUNT(*) as row_count FROM zp_sync.staging_properties
UNION ALL
SELECT 'tasks' as table_name, COUNT(*) as row_count FROM zp_sync.tasks
UNION ALL
SELECT 'task_subitems' as table_name, COUNT(*) as row_count FROM zp_sync.task_subitems
UNION ALL
SELECT 'property_changes' as table_name, COUNT(*) as row_count FROM zp_sync.property_changes
ORDER BY row_count DESC;

-- 4. Análisis específico de sync_logs (puede ser el problema)
SELECT 
    DATE_TRUNC('day', sync_timestamp) as date,
    COUNT(*) as logs_count,
    MIN(sync_timestamp) as first_log,
    MAX(sync_timestamp) as last_log
FROM zp_sync.sync_logs 
GROUP BY DATE_TRUNC('day', sync_timestamp)
ORDER BY date DESC 
LIMIT 10;

-- 5. Análisis de staging_properties por run_id
SELECT 
    run_id,
    COUNT(*) as properties_count,
    MIN(created_at) as oldest,
    MAX(created_at) as newest,
    DATE_TRUNC('day', MIN(created_at)) as date
FROM zp_sync.staging_properties 
GROUP BY run_id 
ORDER BY properties_count DESC 
LIMIT 10;

-- 6. Tamaño aproximado de datos JSON (puede ser muy grande)
SELECT 
    'properties.data_json' as field,
    COUNT(*) as records,
    AVG(LENGTH(data_json::text)) as avg_json_size,
    MAX(LENGTH(data_json::text)) as max_json_size,
    pg_size_pretty((COUNT(*) * AVG(LENGTH(data_json::text)))::bigint) as estimated_total_size
FROM zp_sync.properties 
WHERE data_json IS NOT NULL
UNION ALL
SELECT 
    'staging_properties.data_json' as field,
    COUNT(*) as records,
    AVG(LENGTH(data_json::text)) as avg_json_size,
    MAX(LENGTH(data_json::text)) as max_json_size,
    pg_size_pretty((COUNT(*) * AVG(LENGTH(data_json::text)))::bigint) as estimated_total_size
FROM zp_sync.staging_properties 
WHERE data_json IS NOT NULL;

-- 7. Logs de sync más antiguos (candidatos para limpieza)
SELECT 
    COUNT(*) as total_logs,
    MIN(sync_timestamp) as oldest_log,
    MAX(sync_timestamp) as newest_log,
    COUNT(*) FILTER (WHERE sync_timestamp < NOW() - INTERVAL '30 days') as logs_older_than_30_days,
    COUNT(*) FILTER (WHERE sync_timestamp < NOW() - INTERVAL '7 days') as logs_older_than_7_days
FROM zp_sync.sync_logs;