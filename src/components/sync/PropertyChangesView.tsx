import { useState, useEffect } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { 
  ArrowRight,
  Building2, 
  RefreshCw,
  Filter,
  AlertTriangle,
  DollarSign,
  Home,
  MapPin,
  Calendar
} from 'lucide-react';
import { supabase } from '@/integrations/supabase/client';
import { useToast } from '@/hooks/use-toast';

interface PropertyChange {
  run_id: string;
  external_id: string;
  field_display_name: string;
  old_value: string;
  new_value: string;
  change_significance: string;
  requires_action: boolean;
  created_at: string;
  company_name: string;
}

export const PropertyChangesView = () => {
  const [changes, setChanges] = useState<PropertyChange[]>([]);
  const [loading, setLoading] = useState(true);
  const [filter, setFilter] = useState<string>('all'); // 'all', 'critical', 'high', 'action_required'
  const { toast } = useToast();

  const fetchChanges = async () => {
    try {
      let query = supabase
        .from('property_changes_summary')
        .select('*')
        .order('created_at', { ascending: false })
        .limit(100);

      // Apply filters
      if (filter === 'critical') {
        query = query.eq('change_significance', 'critical');
      } else if (filter === 'high') {
        query = query.in('change_significance', ['critical', 'high']);
      } else if (filter === 'action_required') {
        query = query.eq('requires_action', true);
      }

      const { data, error } = await query;

      if (error) throw error;
      setChanges(data || []);
    } catch (error) {
      console.error('Error fetching property changes:', error);
      toast({
        title: "Error",
        description: "No se pudieron cargar los cambios de propiedades",
        variant: "destructive"
      });
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchChanges();
  }, [filter]);

  const getSignificanceBadge = (significance: string) => {
    switch (significance) {
      case 'critical':
        return <Badge variant="destructive" className="text-xs">Crítico</Badge>;
      case 'high':
        return <Badge variant="secondary" className="bg-orange-100 text-orange-800 text-xs">Alto</Badge>;
      case 'medium':
        return <Badge variant="secondary" className="bg-blue-100 text-blue-800 text-xs">Medio</Badge>;
      case 'low':
        return <Badge variant="outline" className="text-xs">Bajo</Badge>;
      default:
        return <Badge variant="secondary" className="text-xs">Desconocido</Badge>;
    }
  };

  const getFieldIcon = (fieldName: string) => {
    if (!fieldName || typeof fieldName !== 'string') return <AlertTriangle className="h-4 w-4" />;
    if (fieldName.toLowerCase().includes('precio')) return <DollarSign className="h-4 w-4" />;
    if (fieldName.toLowerCase().includes('dirección') || fieldName.toLowerCase().includes('ciudad')) return <MapPin className="h-4 w-4" />;
    if (fieldName.toLowerCase().includes('ambiente') || fieldName.toLowerCase().includes('baño')) return <Home className="h-4 w-4" />;
    if (fieldName.toLowerCase().includes('fecha')) return <Calendar className="h-4 w-4" />;
    return <AlertTriangle className="h-4 w-4" />;
  };

  const formatDate = (dateString: string) => {
    return new Date(dateString).toLocaleString('es-AR', {
      timeZone: 'America/Argentina/Buenos_Aires',
      month: 'short',
      day: 'numeric',
      hour: '2-digit',
      minute: '2-digit'
    });
  };

  const filteredChangesCount = changes.length;
  const criticalChangesCount = changes.filter(c => c.change_significance === 'critical').length;
  const actionRequiredCount = changes.filter(c => c.requires_action).length;

  if (loading) {
    return (
      <Card>
        <CardContent className="flex items-center justify-center py-6">
          <RefreshCw className="h-6 w-6 animate-spin mr-2" />
          <span>Cargando cambios...</span>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center justify-between">
          <div className="flex items-center">
            <Building2 className="h-5 w-5 mr-2" />
            Cambios en Propiedades
          </div>
          <div className="flex items-center space-x-2">
            <Button variant="outline" size="sm" onClick={fetchChanges}>
              <RefreshCw className="h-4 w-4 mr-1" />
              Actualizar
            </Button>
          </div>
        </CardTitle>
        <CardDescription>
          Registro detallado de cambios en las propiedades detectados en las sincronizaciones
        </CardDescription>
      </CardHeader>

      <CardContent className="space-y-4">
        {/* Filter buttons and stats */}
        <div className="flex items-center justify-between">
          <div className="flex space-x-2">
            <Button 
              variant={filter === 'all' ? 'default' : 'outline'} 
              size="sm"
              onClick={() => setFilter('all')}
            >
              Todos ({changes.length})
            </Button>
            <Button 
              variant={filter === 'critical' ? 'default' : 'outline'} 
              size="sm"
              onClick={() => setFilter('critical')}
            >
              Críticos ({criticalChangesCount})
            </Button>
            <Button 
              variant={filter === 'high' ? 'default' : 'outline'} 
              size="sm"
              onClick={() => setFilter('high')}
            >
              Alta Prioridad
            </Button>
            <Button 
              variant={filter === 'action_required' ? 'default' : 'outline'} 
              size="sm"
              onClick={() => setFilter('action_required')}
            >
              <AlertTriangle className="h-3 w-3 mr-1" />
              Requiere Acción ({actionRequiredCount})
            </Button>
          </div>
        </div>

        {filteredChangesCount === 0 ? (
          <div className="text-center py-8">
            <Building2 className="h-12 w-12 mx-auto text-muted-foreground mb-4" />
            <h3 className="text-lg font-medium mb-2">Sin cambios recientes</h3>
            <p className="text-muted-foreground">
              No hay cambios de propiedades registrados para el filtro seleccionado
            </p>
          </div>
        ) : (
          <div className="max-h-[500px] overflow-y-auto space-y-3">
            {changes.map((change, index) => (
              <div key={`${change.run_id}-${change.external_id}-${index}`} 
                   className={`border rounded-lg p-4 space-y-2 ${
                     change.change_significance === 'critical' ? 'border-red-200 bg-red-50' : 
                     change.change_significance === 'high' ? 'border-orange-200 bg-orange-50' : 
                     'border-gray-200'
                   }`}>
                
                <div className="flex items-start justify-between">
                  <div className="flex items-start space-x-3">
                    {getFieldIcon(change.field_display_name)}
                    <div className="flex-1">
                      <div className="font-medium text-sm">
                        {change.field_display_name}
                      </div>
                      <div className="text-xs text-muted-foreground">
                        {change.company_name} • {change.external_id ? change.external_id.slice(0, 8) + '...' : 'Sin ID'}
                      </div>
                    </div>
                  </div>
                  <div className="flex items-center space-x-2">
                    {getSignificanceBadge(change.change_significance)}
                    {change.requires_action && (
                      <Badge variant="outline" className="text-xs">
                        <AlertTriangle className="h-3 w-3 mr-1" />
                        Acción
                      </Badge>
                    )}
                  </div>
                </div>

                {/* Value change visualization */}
                <div className="bg-white border rounded p-3">
                  <div className="flex items-center space-x-2 text-sm">
                    <span className="text-muted-foreground">
                      {change.old_value === 'NULL' ? 'Sin valor' : `"${change.old_value}"`}
                    </span>
                    <ArrowRight className="h-4 w-4 text-blue-500" />
                    <span className="font-medium">
                      {change.new_value === 'NULL' ? 'Sin valor' : `"${change.new_value}"`}
                    </span>
                  </div>
                </div>

                <div className="flex items-center justify-between text-xs text-muted-foreground">
                  <span>{formatDate(change.created_at)}</span>
                  <span>Run: {change.run_id ? change.run_id.slice(0, 8) + '...' : 'Sin ID'}</span>
                </div>
              </div>
            ))}
          </div>
        )}

        <div className="flex justify-between items-center pt-4 border-t text-sm text-muted-foreground">
          <span>
            {filteredChangesCount} cambio{filteredChangesCount !== 1 ? 's' : ''} 
            {filter !== 'all' ? ` (filtrado: ${filter})` : ''}
          </span>
          <span>Últimos 7 días</span>
        </div>
      </CardContent>
    </Card>
  );
};