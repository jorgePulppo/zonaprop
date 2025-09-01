-- Agregar constraint UNIQUE crítico para anti-duplicidad

-- Agregar constraint UNIQUE (source, external_id) para prevenir duplicados absolutos
ALTER TABLE zp_sync.properties 
ADD CONSTRAINT unique_source_external_id UNIQUE (source, external_id);