-- Primero, veamos qué valores de status son válidos
-- y cuál es la estructura del check constraint

-- Ver los valores actuales de status en la tabla
SELECT DISTINCT status 
FROM zp_sync.tasks 
ORDER BY status;

-- Ver cuántas tareas hay en cada status
SELECT 
  status,
  COUNT(*) as count
FROM zp_sync.tasks 
GROUP BY status
ORDER BY count DESC;

-- Intentar obtener información sobre el constraint
-- (esto nos dirá qué valores son válidos)
SELECT 
  conname,
  pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conrelid = 'zp_sync.tasks'::regclass 
  AND contype = 'c'
  AND conname LIKE '%status%';

-- Si no encontramos el constraint, buscar todos los constraints
SELECT 
  conname,
  pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conrelid = 'zp_sync.tasks'::regclass 
  AND contype = 'c';