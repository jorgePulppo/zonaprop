import { useState } from "react";
import { 
  Dialog, 
  DialogContent, 
  DialogDescription, 
  DialogHeader, 
  DialogTitle,
  DialogFooter 
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Badge } from "@/components/ui/badge";
import { Separator } from "@/components/ui/separator";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert";
import { Checkbox } from "@/components/ui/checkbox";
import { 
  Upload, 
  Download, 
  Edit, 
  ExternalLink, 
  MapPin, 
  Building2, 
  DollarSign,
  Image,
  Video,
  FileText,
  Clock,
  CheckCircle2,
  AlertCircle,
  Eye,
  User,
  Phone,
  Mail,
  Home,
  Wrench
} from "lucide-react";
import { taskService } from "@/lib/supabase-zp";
import { toast } from "sonner";
import { MediaViewer } from "@/components/MediaViewer";

interface Task {
  id: string;
  property_id: string;
  type: 'PUBLISH' | 'UNPUBLISH' | 'UPDATE';
  status: 'PENDING' | 'IN_PROGRESS' | 'DONE';
  priority_score: number;
  sla_deadline: string;
  created_at: string;
  updated_at: string;
  metadata_json: any;
  
  // Property data (joined) - según zp_get_tasks_with_details
  property_title?: string;
  property_description?: string;
  property_address?: string;
  property_city?: string;
  property_price?: number;
  property_currency?: string;
  property_operation_type?: string;
  property_internal_id?: string;
  property_external_id?: string;
  company_name?: string;
  portal_url?: string;
  
  // Additional property details from properties table - ALL FIELDS NOW INCLUDED
  property_suites?: number;
  property_bathrooms?: number;
  property_surface?: number;
  property_roofed_surface?: number;
  property_semiroofed_surface?: number;
  property_unroofed_surface?: number;
  property_toilettes?: number;
  property_spaces?: number;
  property_parkings?: number;
  property_year_build?: number;
  property_condition?: string;
  property_orientation?: string;
  
  // Address details from properties - ALL FIELDS NOW INCLUDED
  address_street?: string;
  address_apartment?: string;
  address_floor?: string;
  address_public_street?: string;
  address_is_rounded?: boolean;
  neighborhood?: string;
  province?: string;
  country?: string;
  postal_code?: string;
  
  // Property management - ALL FIELDS NOW INCLUDED
  publish_on_portals?: boolean;
  status_last?: string;
  finished_at?: string;
  agent_email?: string;
  pulppo_created_at?: string;
  pulppo_updated_at?: string;
  
  // Commercial fields
  expenses?: number;
  expenses_included?: boolean;
  
  // Enhanced data with subitems and media
  subitems?: Array<{
    field_name: string;
    field_display_name: string;
    old_value: string;
    new_value: string;
    change_type: 'ADDED' | 'REMOVED' | 'MODIFIED';
    is_completed: boolean;
  }>;
  watermark_images?: Array<{
    status: string;
    originalUrl: string;
    watermarkUrl: string;
    processedAt: string;
  }>;
  videos?: Array<{
    url: string;
    media_type?: string;
    order_index?: number;
    is_fallback?: boolean;
    video_source?: string;
    metadata?: any;
  }>;
  video_fallback_url?: string;
  video_fallback_available?: boolean;
  images?: Array<{
    url: string;
    media_type: string;
    order_index: number;
    is_blueprint_heuristic: boolean;
    metadata: any;
  }>;
  virtual_tour?: string;
  data_json?: any;
}

interface TaskDetailModalProps {
  task: Task | null;
  isOpen: boolean;
  onClose: () => void;
  onTaskUpdate: () => void;
}

export const TaskDetailModal = ({ task, isOpen, onClose, onTaskUpdate }: TaskDetailModalProps) => {
  const [isUpdating, setIsUpdating] = useState(false);
  const [zonapropUrl, setZonapropUrl] = useState('');
  const [completedSubitems, setCompletedSubitems] = useState<string[]>([]);
  const [isMediaViewerOpen, setIsMediaViewerOpen] = useState(false);

  // Utilidades para acceder datos anidados y claves legacy
  const dj = task?.data_json || {};
  const getValue = (path: string, ...aliases: string[]) => {
    const tryKeys = [path, ...aliases];
    for (const key of tryKeys) {
      const nested = key.split('.').reduce((acc: any, k: string) => (acc && acc[k] !== undefined ? acc[k] : undefined), dj);
      if (nested !== undefined && nested !== null && nested !== '') return nested;
      if (dj && dj[key] !== undefined && dj[key] !== null && dj[key] !== '') return dj[key];
    }
    return undefined;
  };

  if (!task) return null;

  const handlePublishComplete = async () => {
    if (!zonapropUrl.trim()) {
      toast.error('La URL de Zonaprop es obligatoria para completar la publicación');
      return;
    }

    setIsUpdating(true);
    try {
      await taskService.completePublishTask(task.id, zonapropUrl);
      toast.success('Tarea de publicación completada exitosamente');
      onTaskUpdate();
    } catch (error) {
      toast.error('Error al completar la tarea de publicación');
      console.error(error);
    } finally {
      setIsUpdating(false);
    }
  };

  const handleUnpublishComplete = async () => {
    setIsUpdating(true);
    try {
      await taskService.completeUnpublishTask(task.id);
      toast.success('Tarea de despublicación completada exitosamente');
      onTaskUpdate();
    } catch (error) {
      toast.error('Error al completar la tarea de despublicación');
      console.error(error);
    } finally {
      setIsUpdating(false);
    }
  };

  const handleUpdateComplete = async () => {
    setIsUpdating(true);
    try {
      await taskService.completeUpdateTask(task.id, completedSubitems);
      toast.success('Tarea de actualización completada exitosamente');
      onTaskUpdate();
    } catch (error) {
      toast.error('Error al completar la tarea de actualización');
      console.error(error);
    } finally {
      setIsUpdating(false);
    }
  };

  const getSLAColor = (deadline: string) => {
    const now = new Date();
    const slaDate = new Date(deadline);
    const hoursUntilDeadline = (slaDate.getTime() - now.getTime()) / (1000 * 60 * 60);
    
    if (hoursUntilDeadline <= 0) return 'destructive';
    if (hoursUntilDeadline <= 2) return 'destructive';
    if (hoursUntilDeadline <= 16) return 'secondary';
    return 'default';
  };

  const getSLAText = (deadline: string) => {
    const now = new Date();
    const slaDate = new Date(deadline);
    const hoursUntilDeadline = (slaDate.getTime() - now.getTime()) / (1000 * 60 * 60);
    
    if (hoursUntilDeadline <= 0) return 'Vencido';
    return `${Math.floor(hoursUntilDeadline)}h restantes`;
  };

  const getTaskIcon = (type: string) => {
    switch (type) {
      case 'PUBLISH': return <Upload className="h-5 w-5" />;
      case 'UNPUBLISH': return <Download className="h-5 w-5" />; 
      case 'UPDATE': return <Edit className="h-5 w-5" />;
      default: return <Clock className="h-5 w-5" />;
    }
  };

  const DataField = ({ label, value, copyable = false }: { label: string; value: any; copyable?: boolean }) => (
    <div className="space-y-1">
      <Label className="text-xs font-medium text-muted-foreground uppercase tracking-wide">{label}</Label>
      <div className={`text-sm ${copyable ? 'font-mono bg-muted p-2 rounded' : ''} ${!value ? 'text-muted-foreground italic' : ''}`}>
        {value || 'No especificado'}
      </div>
    </div>
  );

  const renderPublishTask = () => (
    <div className="space-y-4">
      {/* Botón Ver en Pulppo arriba de todo */}
      <div className="text-center">
        {(() => {
          const externalId =
            task.property_external_id ||
            getValue('external_id', 'externalId', '_id', 'id') ||
            dj?.id || dj?._id;
          if (!externalId) return null;
          return (
            <Button variant="outline" asChild>
              <a
                href={`https://broker.pulppo.ar/captaciones/${externalId}`}
                target="_blank"
                rel="noopener noreferrer"
              >
                <ExternalLink className="h-4 w-4 mr-2" />
                Ver en Pulppo
              </a>
            </Button>
          );
        })()}
      </div>

      {/* Header de la tarea */}
      <Card className="border-blue-200 bg-blue-50/20">
        <CardHeader className="pb-2">
          <CardTitle className="text-lg flex items-center text-blue-800">
            <Upload className="h-4 w-4 mr-2" />
            FICHA PARA PUBLICACIÓN EN ZONAPROP
          </CardTitle>
          <CardDescription className="text-sm text-blue-600">
            Transcribir cada campo exactamente como se muestra en Zonaprop
          </CardDescription>
        </CardHeader>
      </Card>

      {/* SECCIÓN 1: INFORMACIÓN BÁSICA Y UBICACIÓN COMBINADAS */}
      <Card>
        <CardHeader className="pb-2">
          <CardTitle className="text-base text-blue-700 border-b pb-1">
            📋 INFORMACIÓN BÁSICA Y UBICACIÓN
          </CardTitle>
        </CardHeader>
        <CardContent className="pt-3">
          <div className="space-y-4">
            {/* Información Básica */}
            <div>
              <Label className="text-xs font-semibold text-blue-600 uppercase">Información Principal</Label>
              <div className="grid grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-3 mt-2">
                <DataField label="ID Pulppo" value={getValue('internalId') || getValue('_id') || task.property_internal_id} copyable />
                <DataField label="Operación" value={getValue('listing.operation') || task.property_operation_type} />
                <DataField label="Tipo" value={getValue('type') || getValue('Type')} />
                <DataField label="Precio" value={(() => {
                  const price = getValue('listing.price.price') || task.property_price;
                  const currency = getValue('listing.price.currency') || task.property_currency || 'ARS';
                  return price ? `${currency} ${Number(price).toLocaleString()}` : null;
                })()} />
                <DataField label="Expensas" value={(() => {
                  const expenses = getValue('attributes.expenses') || task.expenses;
                  const expensesIncluded = getValue('attributes.expensesIncluded') || task.expenses_included;
                  if (!expenses && !expensesIncluded) return 'No especificadas';
                  if (expensesIncluded) return 'Incluidas en el precio';
                  return expenses ? `$${Number(expenses).toLocaleString()}` : 'No especificadas';
                })()} />
                <DataField label="Inmobiliaria" value={getValue('company.name') || task.company_name} />
                <DataField label="Email Agente" value={getValue('agentSeller.email') || task.agent_email} copyable />
                <DataField label="Publicar en Portales" value={getValue('listing.publishOnPortals') || task.publish_on_portals ? 'Sí' : 'No'} />
              </div>
            </div>

            {/* Ubicación */}
            <div>
              <Label className="text-xs font-semibold text-blue-600 uppercase">Dirección Completa</Label>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mt-2">
                <DataField label="Calle" value={getValue('address.street') || task.address_street || task.property_address?.split(',')[0]} />
                <DataField label="Apartamento" value={getValue('address.apartment') || task.address_apartment} />
                <DataField label="Piso" value={getValue('address.floor') || task.address_floor} />
                <DataField label="Código Postal" value={getValue('address.zip') || task.postal_code} />
              </div>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mt-2">
                <DataField label="Ciudad" value={getValue('address.city.name') || task.property_city} />
                <DataField label="Barrio" value={getValue('address.neighborhood.name') || task.neighborhood} />
                <DataField label="Provincia" value={getValue('address.state.name') || task.province} />
                <DataField label="País" value={getValue('address.country.name') || task.country || 'Argentina'} />
              </div>
              <div className="mt-3">
                <DataField 
                  label="Dirección Pública para Publicar" 
                  value={getValue('address.publicStreet') || task.address_public_street || task.property_address} 
                  copyable 
                />
                {(getValue('listing.addressIsRounded') || task.address_is_rounded) && (
                  <Badge variant="secondary" className="mt-1 text-xs">⚠️ Dirección aproximada</Badge>
                )}
              </div>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* SECCIÓN 2: CARACTERÍSTICAS FÍSICAS Y ECONÓMICAS */}
      <Card>
        <CardHeader className="pb-2">
          <CardTitle className="text-base text-blue-700 border-b pb-1">
            🏠 CARACTERÍSTICAS Y PRECIO
          </CardTitle>
        </CardHeader>
        <CardContent className="pt-3">
          <div className="space-y-3">
            {/* Características Físicas */}
            <div>
              <Label className="text-xs font-semibold text-blue-600 uppercase">Características Físicas</Label>
              <div className="grid grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-2 mt-2">
                <DataField label="Ambientes" value={getValue('attributes.suites', 'Attributes: Suites') || task.property_suites} />
                <DataField label="Baños" value={getValue('attributes.bathrooms') || task.property_bathrooms} />
                <DataField label="Toilettes" value={getValue('attributes.toilettes') || task.property_toilettes} />
                <DataField label="Espacios" value={getValue('attributes.spaces') || task.property_spaces} />
                <DataField label="Cocheras" value={getValue('attributes.parkings') || task.property_parkings} />
                <DataField label="Año Construcción" value={getValue('attributes.yearBuild') || task.property_year_build} />
              </div>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-2 mt-2">
                <DataField label="Sup. Total" value={getValue('attributes.totalSurface') || task.property_surface} />
                <DataField label="Sup. Cubierta" value={getValue('attributes.roofedSurface') || task.property_roofed_surface} />
                <DataField label="Sup. Semicubierta" value={getValue('attributes.semiroofedSurface') || task.property_semiroofed_surface} />
                <DataField label="Sup. Descubierta" value={getValue('attributes.unroofedSurface') || task.property_unroofed_surface} />
              </div>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-2 mt-2">
                <DataField label="Orientación" value={getValue('attributes.orientation') || task.property_orientation} />
                <DataField label="Estado" value={getValue('attributes.condition') || task.property_condition} />
                <DataField label="Disposición" value={getValue('attributes.disposition')} />
                <DataField label="Zonificación" value={getValue('attributes.zonification')} />
              </div>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-2 mt-2">
                <DataField label="Medida Frente" value={getValue('attributes.frontMeasure')} />
                <DataField label="Medida Fondo" value={getValue('attributes.depthMeasure')} />
                <DataField label="Antiguedad" value={getValue('attributes.age')} />
                <DataField label="Luminosidad" value={getValue('attributes.lightCondition')} />
              </div>
            </div>

            {/* Información Económica */}
            <div>
              <Label className="text-xs font-semibold text-blue-600 uppercase">Información Económica</Label>
              <div className="grid grid-cols-1 md:grid-cols-2 gap-3 mt-2">
                <DataField label="Precio de Venta" value={(() => {
                  const price = getValue('listing.price.price') || task.property_price;
                  const currency = getValue('listing.price.currency') || task.property_currency || 'ARS';
                  return price ? `${currency} ${Number(price).toLocaleString()}` : null;
                })()} />
                <DataField label="Título del Listing" value={getValue('listing.title') || task.property_title} copyable />
              </div>
              <div className="grid grid-cols-1 md:grid-cols-2 gap-3 mt-2">
                <DataField label="Expensas" value={(() => {
                  const expenses = getValue('attributes.expenses');
                  const currency = getValue('listing.price.currency') || task.property_currency || 'ARS';
                  return expenses ? `${currency} ${Number(expenses).toLocaleString()}` : null;
                })()} />
                <DataField label="Expensas Incluidas" value={getValue('attributes.expensesIncluded') ? "Sí" : "No"} />
              </div>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* SECCIÓN 3: DESCRIPCIÓN Y TÍTULO */}
      <Card>
        <CardHeader>
          <CardTitle className="text-lg text-blue-700 border-b pb-2">
            📝 TÍTULO Y DESCRIPCIÓN
          </CardTitle>
        </CardHeader>
        <CardContent className="space-y-4">
          <DataField label="Título de la Publicación" value={getValue('listing.title') || task.property_title} copyable />
          <div className="space-y-1">
            <Label className="text-xs font-medium text-muted-foreground uppercase tracking-wide">DESCRIPCIÓN COMPLETA</Label>
            <div className="text-sm bg-muted p-3 rounded border min-h-[100px] whitespace-pre-wrap">
              {getValue('listing.description') || task.property_description || 'No especificada'}
            </div>
          </div>
        </CardContent>
      </Card>

      {/* SECCIÓN 4: CARACTERÍSTICAS Y AMENITIES */}
      <Card>
        <CardHeader>
          <CardTitle className="text-lg text-blue-700 border-b pb-2">
            ✨ CARACTERÍSTICAS Y AMENITIES
          </CardTitle>
        </CardHeader>
        <CardContent className="space-y-6">
          {getValue('Services') && getValue('Services').length > 0 ? (
            <>
              {/* Resumen total */}
              <div className="flex items-center justify-between p-3 bg-blue-50 rounded-lg border border-blue-200">
                <div className="flex items-center space-x-2">
                  <div className="p-2 bg-blue-100 rounded">
                    <Home className="h-4 w-4 text-blue-600" />
                  </div>
                  <span className="text-sm font-medium">Total de Características</span>
                </div>
                <Badge className="bg-blue-600">
                  {getValue('Services').length} elementos
                </Badge>
              </div>

              {/* Servicios agrupados por tipo */}
              {(() => {
                const services = getValue('Services') || [];
                const servicesByType = services.reduce((acc: any, service: any) => {
                  const type = service.type || 0;
                  if (!acc[type]) acc[type] = [];
                  acc[type].push(service);
                  return acc;
                }, {});

                const typeLabels = {
                  1: { label: "Servicios Básicos", color: "bg-blue-500", bgColor: "bg-blue-50", borderColor: "border-blue-200" },
                  2: { label: "Características de la Propiedad", color: "bg-green-500", bgColor: "bg-green-50", borderColor: "border-green-200" },
                  3: { label: "Amenities Adicionales", color: "bg-purple-500", bgColor: "bg-purple-50", borderColor: "border-purple-200" },
                  0: { label: "Otros", color: "bg-gray-500", bgColor: "bg-gray-50", borderColor: "border-gray-200" }
                };

                return Object.entries(servicesByType).map(([type, services]: [string, any]) => {
                  const typeKey = Number(type) as keyof typeof typeLabels;
                  const typeConfig = typeLabels[typeKey];
                  
                  return (
                    <div key={type} className={`p-4 rounded-lg border ${typeConfig.borderColor} ${typeConfig.bgColor}`}>
                      <div className="flex items-center justify-between mb-3">
                        <div className="flex items-center space-x-2">
                          <div className={`w-3 h-3 ${typeConfig.color} rounded-full`}></div>
                          <h4 className="text-sm font-medium text-gray-700">
                            {typeConfig.label}
                          </h4>
                        </div>
                        <Badge variant="secondary" className="text-xs">
                          {services.length} elementos
                        </Badge>
                      </div>
                      
                      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2">
                        {services.map((service: any, index: number) => (
                          <div 
                            key={index} 
                            className="flex items-center space-x-2 p-2 bg-white rounded border text-sm hover:shadow-sm transition-shadow"
                          >
                            <div className={`w-2 h-2 ${typeConfig.color} rounded-full flex-shrink-0`}></div>
                            <span className="text-gray-700 truncate">{service.name}</span>
                          </div>
                        ))}
                      </div>
                    </div>
                  );
                });
              })()}

            </>
          ) : (
            <Alert>
              <AlertCircle className="h-4 w-4" />
              <AlertTitle>Sin características definidas</AlertTitle>
              <AlertDescription>
                No se encontraron servicios o características específicas para esta propiedad.
              </AlertDescription>
            </Alert>
          )}
        </CardContent>
      </Card>

      {/* SECCIÓN 5: INFORMACIÓN DE CONTACTO */}
      <Card>
        <CardHeader>
          <CardTitle className="text-lg text-blue-700 border-b pb-2">
            📞 INFORMACIÓN DE CONTACTO
          </CardTitle>
        </CardHeader>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
            <DataField label="Email del Agente" value={getValue('AgentSeller: Email', 'agentSeller.email') || task.agent_email} copyable />
            <DataField label="Inmobiliaria" value={getValue('Company: Name', 'company.name') || task.company_name} />
            <DataField label="Teléfono Contacto" value={getValue('agentSeller.phone', 'contact.phone')} copyable />
          </div>
        </CardContent>
      </Card>

      {/* SECCIÓN 6: INFORMACIÓN ADICIONAL Y CONTEXTO */}
      {(getValue('nearby_transport') || getValue('nearby_services') || getValue('nearby_education') || getValue('nearby_health') || getValue('observations') || getValue('listing_notes') || getValue('internal_remarks')) && (
        <Card>
          <CardHeader>
            <CardTitle className="text-lg text-blue-700 border-b pb-2">
              ℹ️ INFORMACIÓN ADICIONAL Y CONTEXTO
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-4">
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {getValue('nearby_transport') && (
                <DataField label="Transporte Cercano" value={getValue('nearby_transport')} />
              )}
              {getValue('nearby_services') && (
                <DataField label="Servicios Cercanos" value={getValue('nearby_services')} />
              )}
              {getValue('nearby_education') && (
                <DataField label="Educación Cercana" value={getValue('nearby_education')} />
              )}
              {getValue('nearby_health') && (
                <DataField label="Salud Cercana" value={getValue('nearby_health')} />
              )}
            </div>
            
            {getValue('observations') && (
              <div className="space-y-1">
                <Label className="text-xs font-medium text-muted-foreground uppercase tracking-wide">OBSERVACIONES PÚBLICAS</Label>
                <div className="text-sm bg-blue-50 border border-blue-200 p-3 rounded">
                  {getValue('observations')}
                </div>
              </div>
            )}
            
            {getValue('listing_notes') && (
              <div className="space-y-1">
                <Label className="text-xs font-medium text-muted-foreground uppercase tracking-wide">NOTAS DEL LISTING</Label>
                <div className="text-sm bg-yellow-50 border border-yellow-200 p-3 rounded">
                  {getValue('listing_notes')}
                </div>
              </div>
            )}
            
            {getValue('internal_remarks') && (
              <div className="space-y-1">
                <Label className="text-xs font-medium text-muted-foreground uppercase tracking-wide">NOTAS INTERNAS (NO PUBLICAR)</Label>
                <div className="text-sm bg-red-50 border border-red-200 p-3 rounded">
                  {getValue('internal_remarks')}
                </div>
              </div>
            )}
          </CardContent>
        </Card>
      )}

      {/* SECCIÓN 7: INFORMACIÓN DE SISTEMA */}
      <Card>
        <CardHeader>
          <CardTitle className="text-lg text-blue-700 border-b pb-2">
            🔧 INFORMACIÓN DE SISTEMA
          </CardTitle>
        </CardHeader>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-4 text-xs">
            <DataField label="Creado en Pulppo" value={task.pulppo_created_at ? new Date(task.pulppo_created_at).toLocaleDateString('es-AR') : null} />
            <DataField label="Última actualización Pulppo" value={task.pulppo_updated_at ? new Date(task.pulppo_updated_at).toLocaleDateString('es-AR') : null} />
            <DataField label="Finalizada en Pulppo" value={task.finished_at ? new Date(task.finished_at).toLocaleDateString('es-AR') : 'Activa'} />
            <DataField label="Tarea creada" value={new Date(task.created_at).toLocaleDateString('es-AR')} />
          </div>
        </CardContent>
      </Card>

      {/* RESUMEN DE MEDIOS */}
      <Card>
        <CardHeader>
          <CardTitle className="flex items-center justify-between">
            <span className="flex items-center">
              <Image className="h-5 w-5 mr-2" />
              Medios Disponibles
            </span>
            <Badge variant="outline" className="text-xs">
              {(() => {
                const imagesLen = Math.max((task.images || []).length, (getValue('watermarkImages') as any[] || []).length);
                const vidsLen = (Array.isArray(dj?.videos) ? dj.videos.length : 0) + (getValue('marketing.Video.videoUrl') ? 1 : 0);
                const vtLen = (getValue('virtualTour') || getValue('VirtualTour')) ? 1 : 0;
                return imagesLen + vidsLen + vtLen;
              })()} elementos
            </Badge>
          </CardTitle>
        </CardHeader>
        <CardContent>
          <div className="space-y-4">
            {/* Resumen compacto */}
            <div className="grid grid-cols-2 md:grid-cols-4 gap-4 text-center">
              <div className="p-3 bg-blue-50 rounded-lg border border-blue-200">
                <div className="text-2xl font-bold text-blue-600">
                  {Math.max((task.images || []).length, (getValue('watermarkImages') as any[] || []).length)}
                </div>
                <div className="text-xs text-blue-700 font-medium">Imágenes</div>
              </div>
              <div className="p-3 bg-red-50 rounded-lg border border-red-200">
                <div className="text-2xl font-bold text-red-600">
                  {(Array.isArray(dj?.videos) ? dj.videos.length : 0) + (getValue('marketing.Video.videoUrl') ? 1 : 0)}
                </div>
                <div className="text-xs text-red-700 font-medium">Videos</div>
              </div>
              <div className="p-3 bg-green-50 rounded-lg border border-green-200">
                <div className="text-2xl font-bold text-green-600">
                  {(getValue('virtualTour') || getValue('VirtualTour')) ? 1 : 0}
                </div>
                <div className="text-xs text-green-700 font-medium">Tour 360°</div>
              </div>
              <div className="p-3 bg-gray-50 rounded-lg border border-gray-200">
                <div className="text-2xl font-bold text-gray-600">
                  {(() => {
                    const imagesLen = Math.max((task.images || []).length, (getValue('watermarkImages') as any[] || []).length);
                    const vidsLen = (Array.isArray(dj?.videos) ? dj.videos.length : 0) + (getValue('marketing.Video.videoUrl') ? 1 : 0);
                    const vtLen = (getValue('virtualTour') || getValue('VirtualTour')) ? 1 : 0;
                    return imagesLen + vidsLen + vtLen;
                  })()}
                </div>
                <div className="text-xs text-gray-700 font-medium">Total</div>
              </div>
            </div>

            {/* Preview rápido de imágenes (máximo 6) */}
            {((task.images && task.images.length > 0) || 
              (task.data_json?.watermarkImages && task.data_json.watermarkImages.length > 0) || 
              (task.data_json?.WatermarkImages && task.data_json.WatermarkImages.length > 0)) && (
              <div>
                <Label className="text-sm font-medium text-muted-foreground mb-2 block">
                  Preview de Imágenes
                </Label>
                <div className="grid grid-cols-6 gap-2">
                  {(task.images && task.images.length > 0 
                    ? task.images.slice(0, 6)
                    : (task.data_json?.watermarkImages || task.data_json?.WatermarkImages || []).slice(0, 6)
                  ).map((img: any, index: number) => (
                    <div key={index} className="aspect-square">
                      <img 
                        src={task.images && task.images.length > 0 ? img.url : (img.watermarkUrl || img.url)} 
                        alt={`Preview ${index + 1}`}
                        className="w-full h-full object-cover rounded border opacity-75 hover:opacity-100 transition-opacity"
                      />
                    </div>
                  ))}
                </div>
              </div>
            )}
            
            {/* Botones para visor y descarga */}
            <div className="pt-2 border-t space-y-2">
              <Button 
                onClick={() => setIsMediaViewerOpen(true)}
                className="w-full"
                variant="outline"
              >
                <Eye className="h-4 w-4 mr-2" />
                Ver Todos los Medios
              </Button>
              <Button 
                onClick={async () => {
                  const allImages = [
                    ...(task.images || []),
                    ...(task.data_json?.watermarkImages || []).map((img: any) => ({ url: img.watermarkUrl || img.url })),
                    ...(task.data_json?.WatermarkImages || []).map((img: any) => ({ url: img.watermarkUrl || img.url }))
                  ];
                  
                  if (allImages.length === 0) {
                    toast.error('No hay imágenes disponibles para descargar');
                    return;
                  }
                  
                  for (let i = 0; i < allImages.length; i++) {
                    try {
                      const response = await fetch(allImages[i].url);
                      const blob = await response.blob();
                      const url = window.URL.createObjectURL(blob);
                      const link = document.createElement('a');
                      link.href = url;
                      const fileName = `${task.property_internal_id || 'propiedad'}_imagen_${i + 1}.jpg`;
                      link.download = fileName;
                      document.body.appendChild(link);
                      link.click();
                      document.body.removeChild(link);
                      window.URL.revokeObjectURL(url);
                      
                      // Pequeña pausa entre descargas para evitar saturar el navegador
                      if (i < allImages.length - 1) {
                        await new Promise(resolve => setTimeout(resolve, 500));
                      }
                    } catch (error) {
                      console.error(`Error descargando imagen ${i + 1}:`, error);
                    }
                  }
                  
                  toast.success(`Descarga iniciada para ${allImages.length} imágenes`);
                }}
                className="w-full"
                variant="secondary"
              >
                <Download className="h-4 w-4 mr-2" />
                Descargar Todas las Imágenes
              </Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* URL INPUT */}
      <Card>
        <CardHeader>
          <CardTitle className="text-lg">Completar Publicación</CardTitle>
          <CardDescription>
            Una vez publicada la propiedad en Zonaprop, ingresa la URL para completar esta tarea.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <div className="space-y-4">
            <div>
              <Label htmlFor="zonaprop-url">URL de Zonaprop *</Label>
              <Input
                id="zonaprop-url"
                placeholder="https://www.zonaprop.com.ar/propiedades/..."
                value={zonapropUrl}
                onChange={(e) => setZonapropUrl(e.target.value)}
                className="mt-1"
              />
            </div>
            <Button 
              onClick={handlePublishComplete}
              disabled={isUpdating || !zonapropUrl.trim()}
              className="w-full"
            >
              {isUpdating ? (
                <>
                  <Clock className="h-4 w-4 mr-2 animate-spin" />
                  Completando...
                </>
              ) : (
                <>
                  <CheckCircle2 className="h-4 w-4 mr-2" />
                  Marcar como Publicada
                </>
              )}
            </Button>
          </div>
        </CardContent>
      </Card>

    </div>
  );

  const renderUnpublishTask = () => (
    <div className="space-y-6">
      <Card>
        <CardHeader>
          <CardTitle>Propiedad a Despublicar</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="space-y-2">
            <p><strong>Título:</strong> {task.property_title}</p>
            <p><strong>Dirección:</strong> {task.property_address}</p>
            <p><strong>Precio:</strong> {task.property_currency} {task.property_price?.toLocaleString()}</p>
            {task.portal_url && <p><strong>URL actual:</strong> <a href={task.portal_url} target="_blank" rel="noopener noreferrer" className="text-blue-600 hover:underline">{task.portal_url}</a></p>}
          </div>
          <Button 
            onClick={handleUnpublishComplete}
            disabled={isUpdating}
            className="w-full mt-4"
            variant="destructive"
          >
            {isUpdating ? (
              <>
                <Clock className="h-4 w-4 mr-2 animate-spin" />
                Procesando...
              </>
            ) : (
              <>
                <Download className="h-4 w-4 mr-2" />
                Confirmar Despublicación
              </>
            )}
          </Button>
        </CardContent>
      </Card>
    </div>
  );

  const renderUpdateTask = () => (
    <div className="space-y-6">
      <Card>
        <CardHeader>
          <CardTitle>Cambios Detectados</CardTitle>
          <CardDescription>Marca los cambios que has actualizado en Zonaprop</CardDescription>
        </CardHeader>
        <CardContent>
          {task.subitems && task.subitems.length > 0 ? (
            <div className="space-y-3">
              {task.subitems.map((item, index) => (
                <div key={index} className="flex items-center space-x-2 p-3 border rounded">
                  <Checkbox 
                    id={`subitem-${index}`}
                    checked={completedSubitems.includes(item.field_name)}
                    onCheckedChange={(checked) => {
                      if (checked) {
                        setCompletedSubitems([...completedSubitems, item.field_name]);
                      } else {
                        setCompletedSubitems(completedSubitems.filter(name => name !== item.field_name));
                      }
                    }}
                  />
                  <div className="flex-1">
                    <Label htmlFor={`subitem-${index}`} className="cursor-pointer">
                      <strong>{item.field_display_name}:</strong> {item.old_value} → {item.new_value}
                    </Label>
                  </div>
                  <Badge variant={item.change_type === 'ADDED' ? 'default' : item.change_type === 'REMOVED' ? 'destructive' : 'secondary'}>
                    {item.change_type}
                  </Badge>
                </div>
              ))}
              <Button 
                onClick={handleUpdateComplete}
                disabled={isUpdating || completedSubitems.length === 0}
                className="w-full mt-4"
              >
                {isUpdating ? (
                  <>
                    <Clock className="h-4 w-4 mr-2 animate-spin" />
                    Completando...
                  </>
                ) : (
                  <>
                    <CheckCircle2 className="h-4 w-4 mr-2" />
                    Marcar Cambios como Completados
                  </>
                )}
              </Button>
            </div>
          ) : (
            <p className="text-muted-foreground">No hay cambios específicos detectados.</p>
          )}
        </CardContent>
      </Card>

      {/* Link a Pulppo */}
      <div className="text-center">
        <Button variant="outline" asChild>
          <a 
            href={`https://broker.pulppo.ar/captaciones/${task.property_internal_id || getValue('ID')}`}
            target="_blank"
            rel="noopener noreferrer"
          >
            <ExternalLink className="h-4 w-4 mr-2" />
            Ver en Pulppo
          </a>
        </Button>
      </div>
    </div>
  );

  return (
    <>
      <Dialog open={isOpen} onOpenChange={onClose}>
        <DialogContent className="max-w-4xl max-h-[90vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle className="flex items-center space-x-3">
              {getTaskIcon(task.type)}
              <span>Tarea: {task.type}</span>
              <Badge variant={getSLAColor(task.sla_deadline)}>
                <Clock className="h-3 w-3 mr-1" />
                {getSLAText(task.sla_deadline)}
              </Badge>
              <Badge variant="outline">{task.status}</Badge>
            </DialogTitle>
            <DialogDescription>
              Creada el {new Date(task.created_at).toLocaleDateString('es-AR')} - 
              ID: {task.id.substring(0, 8)}
            </DialogDescription>
          </DialogHeader>

          <Separator />

          <div className="py-4">
            {task.type === 'PUBLISH' && renderPublishTask()}
            {task.type === 'UNPUBLISH' && renderUnpublishTask()}
            {task.type === 'UPDATE' && renderUpdateTask()}
          </div>
        </DialogContent>
      </Dialog>

      {/* Media Viewer Modal */}
      <MediaViewer
        isOpen={isMediaViewerOpen}
        onClose={() => setIsMediaViewerOpen(false)}
        propertyTitle={task.property_title || 'Propiedad'}
        images={task.images}
        watermarkImages={task.watermark_images || task.data_json?.watermarkImages || task.data_json?.WatermarkImages}
        videos={task.videos || task.data_json?.videos || []}
        virtualTour={task.virtual_tour || getValue('virtualTour') || getValue('VirtualTour')}
        videoFallbackUrl={task.video_fallback_url}
        videoFallbackAvailable={task.video_fallback_available}
        dataJson={task.data_json}
      />
    </>
  );
};