-- Arreglar problemas de seguridad detectados

-- Arreglar función sin search_path 
CREATE OR REPLACE FUNCTION zp_sync.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = zp_sync;

-- Cargar diccionario de campos desde los requerimientos
INSERT INTO zp_sync.field_dictionary (field_name, display_name, description) VALUES 
('_id', 'ID Único', 'Identificador único'),
('company.name', 'Inmobiliaria', 'Nombre de la inmobiliaria'),
('internalId', 'ID Pulppo', 'ID interno del sistema'),
('agentSeller.email', 'Email Agente', 'Email del agente vendedor'),
('status.last', 'Estado Actual', 'Estado actual (cancelled/completed/published)'),
('type', 'Tipo Propiedad', 'Tipo de propiedad (Departamento, Casa, etc.)'),
('listing.publishOnPortals', 'Publicar en Portales', 'Habilitada para portales (true/false)'),
('listing.addressIsRounded', 'Dirección Aproximada', 'Si la dirección está redondeada por privacidad'),
('listing.operation', 'Tipo Operación', 'Tipo operación (sale/rent)'),
('listing.price.currency', 'Moneda', 'Moneda del precio'),
('listing.price.price', 'Precio', 'Precio actual'),
('listing.value', 'Valor Numérico', 'Valor numérico para comparaciones'),
('listing.description', 'Descripción', 'Descripción completa del listado'),
('listing.title', 'Título', 'Título del listado'),
('pictures', 'Fotos', 'Array completo de imágenes'),
('services', 'Servicios', 'Array de servicios de la propiedad'),
('address.city.name', 'Ciudad', 'Nombre de la ciudad'),
('address.floor', 'Piso', 'Número de piso'),
('address.state.name', 'Provincia', 'Nombre del estado/provincia'),
('address.zip', 'Código Postal', 'Código postal'),
('address.street', 'Dirección', 'Calle y número'),
('address.country.name', 'País', 'Nombre del país'),
('address.subsubdivision.name', 'Subdivisión Menor', 'Subdivisión geográfica menor'),
('address.neighborhood.name', 'Barrio', 'Nombre del barrio'),
('address.subdivision.name', 'Subdivisión', 'Subdivisión geográfica'),
('address.publicStreet', 'Dirección Pública', 'Dirección pública mostrable en portales'),
('address.apartment', 'Departamento', 'Número de departamento'),
('attributes.suites', 'Dormitorios', 'Cantidad de dormitorios'),
('attributes.bathrooms', 'Baños', 'Cantidad de baños'),
('attributes.expenses', 'Expensas', 'Monto de expensas'),
('attributes.spaces', 'Ambientes', 'Cantidad de ambientes'),
('attributes.parkings', 'Cocheras', 'Cantidad de estacionamientos'),
('attributes.roofedSurface', 'Superficie Cubierta', 'Superficie cubierta'),
('attributes.expensesIncluded', 'Expensas Incluidas', 'Si expensas están incluidas'),
('attributes.surface', 'Superficie', 'Superficie (campo alternativo)'),
('attributes.totalSurface', 'Superficie Total', 'Superficie total'),
('attributes.disposition', 'Disposición', 'Disposición (front, back, etc.)'),
('attributes.frontMeasure', 'Medida Frente', 'Medida del frente'),
('attributes.toilettes', 'Toilettes', 'Cantidad de toilettes'),
('attributes.depthMeasure', 'Medida Profundidad', 'Medida de profundidad'),
('attributes.yearBuild', 'Año Construcción', 'Año de construcción'),
('attributes.condition', 'Estado Conservación', 'Estado de conservación'),
('attributes.semiroofedSurface', 'Superficie Semicubierta', 'Superficie semicubierta'),
('attributes.zonification', 'Zonificación', 'Zonificación del terreno'),
('attributes.unroofedSurface', 'Superficie Descubierta', 'Superficie descubierta'),
('attributes.orientation', 'Orientación', 'Orientación de la propiedad'),
('videos', 'Videos', 'Array completo de videos'),
('createdAt', 'Fecha Creación', 'Fecha de creación'),
('updatedAt', 'Fecha Modificación', 'Fecha de última modificación'),
('virtualTour', 'Tour Virtual', 'Tour virtual de la propiedad'),
('watermarkImages', 'Fotos con Marca', 'Array de fotos con marca de agua'),
('finishedAt', 'Fecha Finalización', 'Fecha de finalización/baja'),
('marketing.Video.videoUrl', 'URL Video Marketing', 'URL del video de marketing');