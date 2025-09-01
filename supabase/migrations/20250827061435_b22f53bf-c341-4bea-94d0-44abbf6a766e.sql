-- Fase 2: Motor de diffs y generación de tareas

-- Tabla principal de tareas para Data Entry
CREATE TABLE zp_sync.tasks (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  property_id UUID NOT NULL REFERENCES zp_sync.properties(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('PUBLISH', 'UNPUBLISH', 'UPDATE')),
  status TEXT NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD', 'DONE')),
  priority_score INTEGER NOT NULL DEFAULT 0,
  sla_deadline TIMESTAMPTZ NOT NULL DEFAULT (now() + INTERVAL '2 hours'),
  metadata_json JSONB DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Índices y constraint único crítico
CREATE INDEX idx_tasks_property_type ON zp_sync.tasks(property_id, type);
CREATE INDEX idx_tasks_status_sla ON zp_sync.tasks(status, sla_deadline);
CREATE INDEX idx_tasks_created_at ON zp_sync.tasks(created_at DESC);

-- CONSTRAINT ÚNICO: solo 1 tarea abierta por (propiedad, tipo)
CREATE UNIQUE INDEX idx_tasks_unique_open 
ON zp_sync.tasks(property_id, type) 
WHERE status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD');

-- Histórico de revisiones cuando se fusionan cambios
CREATE TABLE zp_sync.task_revisions (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  task_id UUID NOT NULL REFERENCES zp_sync.tasks(id) ON DELETE CASCADE,
  revision_number INTEGER NOT NULL DEFAULT 1,
  changes_merged JSONB NOT NULL DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_task_revisions_task_id ON zp_sync.task_revisions(task_id, revision_number);

-- Subtareas por campo para tipo UPDATE
CREATE TABLE zp_sync.task_subitems (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  task_id UUID NOT NULL REFERENCES zp_sync.tasks(id) ON DELETE CASCADE,
  field_name TEXT NOT NULL,
  old_value TEXT,
  new_value TEXT,
  is_completed BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_task_subitems_task_id ON zp_sync.task_subitems(task_id);
CREATE INDEX idx_task_subitems_completed ON zp_sync.task_subitems(task_id, is_completed);

-- URLs de portales por propiedad
CREATE TABLE zp_sync.portal_links (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  property_id UUID NOT NULL REFERENCES zp_sync.properties(id) ON DELETE CASCADE,
  portal_name TEXT NOT NULL DEFAULT 'zonaprop',
  url TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_portal_links_property ON zp_sync.portal_links(property_id, portal_name, is_active);

-- Diccionario de campos para UI
CREATE TABLE zp_sync.field_dictionary (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  field_name TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  description TEXT,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Insertar campos relevantes según tu lista blanca
INSERT INTO zp_sync.field_dictionary (field_name, display_name, description) VALUES
('listing.publishOnPortals', 'Publicar en portales', 'Indica si la propiedad debe publicarse en portales externos'),
('status.last', 'Estado', 'Estado actual de la propiedad (activa, cancelada, completada)'),
('finishedAt', 'Fecha finalización', 'Fecha en que se completó o canceló la operación'),
('listing.price.price', 'Precio', 'Precio de venta o alquiler de la propiedad'),
('listing.price.currency', 'Moneda', 'Moneda del precio (ARS, USD)'),
('attributes.expenses', 'Expensas', 'Monto de las expensas mensuales'),
('attributes.expensesIncluded', 'Expensas incluidas', 'Si las expensas están incluidas en el precio'),
('listing.operation', 'Operación', 'Tipo de operación (venta, alquiler)'),
('listing.title', 'Título', 'Título principal del anuncio'),
('listing.description', 'Descripción', 'Descripción detallada de la propiedad'),
('type', 'Tipo de propiedad', 'Casa, departamento, oficina, etc.'),
('internalId', 'ID interno', 'Identificador interno de la inmobiliaria'),
('company.name', 'Inmobiliaria', 'Nombre de la empresa inmobiliaria'),
('address.publicStreet', 'Dirección pública', 'Dirección visible en el anuncio'),
('address.street', 'Dirección real', 'Dirección real de la propiedad'),
('address.apartment', 'Departamento', 'Número de departamento o unidad'),
('address.floor', 'Piso', 'Número de piso'),
('address.city.name', 'Ciudad', 'Ciudad donde se ubica la propiedad'),
('address.neighborhood.name', 'Barrio', 'Barrio de la propiedad'),
('address.zip', 'Código postal', 'Código postal de la ubicación'),
('attributes.suites', 'Suites', 'Cantidad de suites'),
('attributes.bathrooms', 'Baños', 'Cantidad de baños'),
('attributes.toilettes', 'Toilettes', 'Cantidad de toilettes'),
('attributes.spaces', 'Ambientes', 'Cantidad total de ambientes'),
('attributes.parkings', 'Cocheras', 'Cantidad de cocheras'),
('attributes.roofedSurface', 'Superficie cubierta', 'Metros cuadrados cubiertos'),
('attributes.totalSurface', 'Superficie total', 'Metros cuadrados totales'),
('attributes.yearBuild', 'Año construcción', 'Año de construcción del inmueble'),
('attributes.condition', 'Estado', 'Estado de conservación'),
('watermarkImages', 'Imágenes con marca de agua', 'Fotos oficiales para publicar'),
('videos', 'Videos', 'Videos de la propiedad'),
('virtualTour', 'Tour virtual', 'Tour virtual 360° de la propiedad');

-- Trigger para updated_at en tasks
CREATE TRIGGER update_tasks_updated_at
  BEFORE UPDATE ON zp_sync.tasks
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- Trigger para updated_at en portal_links  
CREATE TRIGGER update_portal_links_updated_at
  BEFORE UPDATE ON zp_sync.portal_links
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- Función para generar tareas post-merge
CREATE OR REPLACE FUNCTION zp_sync.generate_tasks_for_properties(p_run_id UUID)
RETURNS TABLE(
  tasks_created INTEGER,
  tasks_merged INTEGER,
  publish_tasks INTEGER,
  unpublish_tasks INTEGER,
  update_tasks INTEGER,
  summary JSONB
) 
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  prop_record RECORD;
  existing_task RECORD;
  task_id UUID;
  tasks_created_count INTEGER := 0;
  tasks_merged_count INTEGER := 0;
  publish_count INTEGER := 0;
  unpublish_count INTEGER := 0;
  update_count INTEGER := 0;
  has_portal_url BOOLEAN;
  should_publish BOOLEAN;
  should_unpublish BOOLEAN;
  should_update BOOLEAN;
  changes_detected JSONB;
BEGIN
  -- Procesar cada propiedad de la corrida
  FOR prop_record IN 
    SELECT p.*, sp.hash_relevante as new_hash
    FROM properties p
    JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
    WHERE sp.run_id = p_run_id
  LOOP
    -- Verificar si tiene URL de portal
    SELECT EXISTS(
      SELECT 1 FROM portal_links 
      WHERE property_id = prop_record.id AND is_active = true
    ) INTO has_portal_url;
    
    -- Determinar qué tareas necesita
    should_publish := (
      prop_record.publish_on_portals = true 
      AND prop_record.status_last NOT IN ('cancelled', 'completed')
      AND prop_record.finished_at IS NULL
      AND NOT has_portal_url
    );
    
    should_unpublish := (
      has_portal_url 
      AND (
        prop_record.publish_on_portals = false 
        OR prop_record.status_last IN ('cancelled', 'completed')
        OR prop_record.finished_at IS NOT NULL
      )
    );
    
    should_update := (
      has_portal_url 
      AND prop_record.publish_on_portals = true
      AND prop_record.status_last NOT IN ('cancelled', 'completed') 
      AND prop_record.finished_at IS NULL
      AND prop_record.hash_relevante IS DISTINCT FROM prop_record.new_hash
    );

    -- PUBLISH TASK
    IF should_publish THEN
      -- Buscar tarea existente
      SELECT * INTO existing_task 
      FROM tasks 
      WHERE property_id = prop_record.id 
        AND type = 'PUBLISH' 
        AND status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD');
        
      IF existing_task.id IS NOT NULL THEN
        -- Fusionar cambios en tarea existente
        PERFORM zp_sync.merge_task_changes(existing_task.id, prop_record.new_hash::jsonb);
        tasks_merged_count := tasks_merged_count + 1;
      ELSE
        -- Crear nueva tarea PUBLISH
        INSERT INTO tasks (property_id, type, metadata_json) 
        VALUES (prop_record.id, 'PUBLISH', jsonb_build_object('hash', prop_record.new_hash))
        RETURNING id INTO task_id;
        tasks_created_count := tasks_created_count + 1;
        publish_count := publish_count + 1;
      END IF;
    END IF;

    -- UNPUBLISH TASK  
    IF should_unpublish THEN
      SELECT * INTO existing_task 
      FROM tasks 
      WHERE property_id = prop_record.id 
        AND type = 'UNPUBLISH' 
        AND status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD');
        
      IF existing_task.id IS NOT NULL THEN
        PERFORM zp_sync.merge_task_changes(existing_task.id, prop_record.new_hash::jsonb);
        tasks_merged_count := tasks_merged_count + 1;
      ELSE
        INSERT INTO tasks (property_id, type, metadata_json) 
        VALUES (prop_record.id, 'UNPUBLISH', jsonb_build_object('hash', prop_record.new_hash))
        RETURNING id INTO task_id;
        tasks_created_count := tasks_created_count + 1;
        unpublish_count := unpublish_count + 1;
      END IF;
    END IF;

    -- UPDATE TASK
    IF should_update THEN
      SELECT * INTO existing_task 
      FROM tasks 
      WHERE property_id = prop_record.id 
        AND type = 'UPDATE' 
        AND status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD');
        
      IF existing_task.id IS NOT NULL THEN
        PERFORM zp_sync.merge_task_changes(existing_task.id, prop_record.new_hash::jsonb);
        tasks_merged_count := tasks_merged_count + 1;
      ELSE
        INSERT INTO tasks (property_id, type, metadata_json) 
        VALUES (prop_record.id, 'UPDATE', jsonb_build_object('hash', prop_record.new_hash))
        RETURNING id INTO task_id;
        
        -- Crear subitems para UPDATE (campos que cambiaron)
        -- Por ahora creamos placeholder, en siguiente iteración se implementará diff detallado
        INSERT INTO task_subitems (task_id, field_name, old_value, new_value)
        VALUES (task_id, 'hash_relevante', prop_record.hash_relevante, prop_record.new_hash);
        
        tasks_created_count := tasks_created_count + 1;
        update_count := update_count + 1;
      END IF;
    END IF;

  END LOOP;

  -- Retornar resumen
  RETURN QUERY SELECT 
    tasks_created_count,
    tasks_merged_count, 
    publish_count,
    unpublish_count,
    update_count,
    jsonb_build_object(
      'run_id', p_run_id,
      'processed_at', now(),
      'total_tasks', tasks_created_count + tasks_merged_count
    );
END;
$$;

-- Función para fusionar cambios en tareas existentes
CREATE OR REPLACE FUNCTION zp_sync.merge_task_changes(p_task_id UUID, p_new_data JSONB)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER  
SET search_path TO 'zp_sync'
AS $$
DECLARE
  current_revision INTEGER;
BEGIN
  -- Obtener número de revisión actual
  SELECT COALESCE(MAX(revision_number), 0) + 1 
  INTO current_revision
  FROM task_revisions 
  WHERE task_id = p_task_id;
  
  -- Registrar la fusión
  INSERT INTO task_revisions (task_id, revision_number, changes_merged)
  VALUES (p_task_id, current_revision, p_new_data);
  
  -- Actualizar metadatos de la tarea
  UPDATE tasks 
  SET 
    metadata_json = metadata_json || p_new_data,
    updated_at = now(),
    sla_deadline = CASE 
      WHEN status = 'PENDING' THEN now() + INTERVAL '2 hours'
      ELSE sla_deadline 
    END
  WHERE id = p_task_id;
END;
$$;

-- Función pública para generar tareas (wrapper)
CREATE OR REPLACE FUNCTION public.zp_generate_tasks(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
BEGIN
  SELECT * INTO result FROM zp_sync.generate_tasks_for_properties(p_run_id);
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_merged', result.tasks_merged,
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'summary', result.summary
  );
END;
$$;