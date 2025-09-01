-- Agregar campos expenses y expensesIncluded a las tablas de propiedades
-- Estos campos son parte de la información comercial según el plan original

-- Agregar a la tabla principal properties
ALTER TABLE zp_sync.properties 
ADD COLUMN expenses NUMERIC,
ADD COLUMN expenses_included BOOLEAN DEFAULT FALSE;

-- Agregar a la tabla de staging
ALTER TABLE zp_sync.stage_properties 
ADD COLUMN expenses NUMERIC,
ADD COLUMN expenses_included BOOLEAN DEFAULT FALSE;

-- Crear índice para consultas por expenses si es necesario
CREATE INDEX IF NOT EXISTS idx_properties_expenses ON zp_sync.properties(expenses) WHERE expenses IS NOT NULL;