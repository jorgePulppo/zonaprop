-- Query segura para finalizar tareas usando valores válidos de status
-- Probamos con diferentes valores posibles

-- Primero, veamos qué valores de status existen
SELECT DISTINCT status, COUNT(*) as count
FROM zp_sync.tasks 
GROUP BY status
ORDER BY status;

-- Opción 1: Intentar con 'DONE'
UPDATE zp_sync.tasks 
SET 
  status = 'DONE',
  updated_at = now()
WHERE status IN ('PENDING', 'IN_PROGRESS')
LIMIT 1; -- Solo una para probar

-- Si funciona, actualizar todas:
-- UPDATE zp_sync.tasks 
-- SET status = 'DONE', updated_at = now()
-- WHERE status IN ('PENDING', 'IN_PROGRESS');

-- Opción 2: Intentar con 'SUCCESS'
-- UPDATE zp_sync.tasks 
-- SET status = 'SUCCESS', updated_at = now()
-- WHERE status IN ('PENDING', 'IN_PROGRESS')
-- LIMIT 1;

-- Opción 3: Intentar con 'PROCESSED'
-- UPDATE zp_sync.tasks 
-- SET status = 'PROCESSED', updated_at = now()
-- WHERE status IN ('PENDING', 'IN_PROGRESS')
-- LIMIT 1;

-- Opción 4: Simplemente cambiar a 'SUPERSEDED' que ya sabemos que existe
-- UPDATE zp_sync.tasks 
-- SET status = 'SUPERSEDED', updated_at = now()
-- WHERE status IN ('PENDING', 'IN_PROGRESS');

-- Ver el resultado
SELECT 
  status,
  type,
  COUNT(*) as count
FROM zp_sync.tasks 
GROUP BY status, type
ORDER BY status, type;