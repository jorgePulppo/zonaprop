import { useState, useEffect } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Separator } from '@/components/ui/separator';
import { 
  History, 
  CheckCircle2, 
  XCircle, 
  Clock, 
  Database,
  Plus,
  RefreshCw,
  AlertTriangle,
  ChevronDown,
  ChevronRight
} from 'lucide-react';
import { supabase } from '@/integrations/supabase/client';
import { useToast } from '@/hooks/use-toast';

interface SyncLogEntry {
  id: string;
  sync_timestamp: string;
  status: string;
  sync_duration_ms: number | null;
  total_properties_fetched: number;
  new_properties: number;
  updated_properties: number;
  properties_with_changes: number;
  error_message: string | null;
  created_at: string;
}

export const SyncHistoryLog = () => {
  const [logs, setLogs] = useState<SyncLogEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [expandedLogs, setExpandedLogs] = useState<Set<string>>(new Set());
  const [limit, setLimit] = useState(50); // Cargar más registros para scroll interno
  const { toast } = useToast();

  const fetchSyncLogs = async () => {
    try {
      const { data, error } = await supabase
        .from('sync_logs')
        .select('*')
        .order('created_at', { ascending: false })
        .limit(limit);

      if (error) throw error;
      setLogs(data || []);
    } catch (error) {
      console.error('Error fetching sync logs:', error);
      toast({
        title: "Error",
        description: "No se pudieron cargar los logs de sincronización",
        variant: "destructive"
      });
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchSyncLogs();
  }, [limit]);

  const toggleLogExpansion = (logId: string) => {
    setExpandedLogs(prev => {
      const newSet = new Set(prev);
      if (newSet.has(logId)) {
        newSet.delete(logId);
      } else {
        newSet.add(logId);
      }
      return newSet;
    });
  };

  const getStatusIcon = (status: string) => {
    switch (status) {
      case 'success':
        return <CheckCircle2 className="h-4 w-4 text-green-500" />;
      case 'error':
        return <XCircle className="h-4 w-4 text-red-500" />;
      default:
        return <AlertTriangle className="h-4 w-4 text-yellow-500" />;
    }
  };

  const getStatusBadge = (status: string) => {
    switch (status) {
      case 'success':
        return <Badge variant="default" className="bg-green-100 text-green-800">Exitoso</Badge>;
      case 'error':
        return <Badge variant="destructive">Error</Badge>;
      default:
        return <Badge variant="secondary">Desconocido</Badge>;
    }
  };

  const formatDuration = (ms: number | null) => {
    if (!ms) return '--';
    const seconds = Math.round(ms / 1000);
    const minutes = Math.floor(seconds / 60);
    const remainingSeconds = seconds % 60;
    
    if (minutes > 0) {
      return `${minutes}m ${remainingSeconds}s`;
    }
    return `${seconds}s`;
  };

  const formatDate = (dateString: string) => {
    return new Date(dateString).toLocaleString('es-AR', {
      timeZone: 'America/Argentina/Buenos_Aires',
      year: 'numeric',
      month: 'short',
      day: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit'
    });
  };

  if (loading) {
    return (
      <Card>
        <CardContent className="flex items-center justify-center py-6">
          <RefreshCw className="h-6 w-6 animate-spin mr-2" />
          <span>Cargando historial...</span>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center">
          <History className="h-5 w-5 mr-2" />
          Historial de Sincronización
        </CardTitle>
        <CardDescription>
          Registro detallado de las últimas sincronizaciones realizadas
        </CardDescription>
      </CardHeader>

      <CardContent className="space-y-4">
        {logs.length === 0 ? (
          <div className="text-center py-8">
            <Database className="h-12 w-12 mx-auto text-muted-foreground mb-4" />
            <h3 className="text-lg font-medium mb-2">Sin registros</h3>
            <p className="text-muted-foreground">
              No hay registros de sincronización disponibles
            </p>
          </div>
        ) : (
          <div className="max-h-[600px] overflow-y-auto space-y-3 pr-2">
            {logs.map((log, index) => {
              const isExpanded = expandedLogs.has(log.id);
              
              return (
                <div key={log.id} className="border rounded-lg p-4 space-y-3">
                  <div 
                    className="flex items-center justify-between cursor-pointer"
                    onClick={() => toggleLogExpansion(log.id)}
                  >
                    <div className="flex items-center space-x-3">
                      {getStatusIcon(log.status)}
                      <div>
                        <div className="font-medium">
                          Sync #{logs.length - index}
                        </div>
                        <div className="text-sm text-muted-foreground">
                          {formatDate(log.sync_timestamp)}
                        </div>
                      </div>
                    </div>
                    
                    <div className="flex items-center space-x-2">
                      {getStatusBadge(log.status)}
                      <div className="text-sm text-muted-foreground">
                        {formatDuration(log.sync_duration_ms)}
                      </div>
                      {isExpanded ? (
                        <ChevronDown className="h-4 w-4" />
                      ) : (
                        <ChevronRight className="h-4 w-4" />
                      )}
                    </div>
                  </div>

                  {/* Métricas rápidas siempre visibles */}
                  <div className="grid grid-cols-3 gap-4 text-sm">
                    <div className="flex items-center">
                      <Database className="h-4 w-4 text-muted-foreground mr-1" />
                      <span>Total: {log.total_properties_fetched ? log.total_properties_fetched.toLocaleString() : '0'}</span>
                    </div>
                    <div className="flex items-center">
                      <Plus className="h-4 w-4 text-green-500 mr-1" />
                      <span>Nuevas: {log.new_properties}</span>
                    </div>
                    <div className="flex items-center">
                      <RefreshCw className="h-4 w-4 text-blue-500 mr-1" />
                      <span>Actualizadas: {log.updated_properties}</span>
                    </div>
                  </div>

                  {isExpanded && (
                    <>
                      <Separator />
                      <div className="space-y-3">
                        <div className="grid grid-cols-2 gap-4 text-sm">
                          <div>
                            <div className="font-medium">Propiedades con cambios</div>
                            <div className="text-muted-foreground">
                              {log.properties_with_changes ? log.properties_with_changes.toLocaleString() : '0'}
                            </div>
                          </div>
                          <div>
                            <div className="font-medium">ID del Sync</div>
                            <div className="text-muted-foreground font-mono text-xs">
                              {log.id}
                            </div>
                          </div>
                        </div>

                        {log.error_message && (
                          <div className="p-3 rounded-lg bg-red-50 border border-red-200">
                            <div className="flex items-center mb-2">
                              <XCircle className="h-4 w-4 text-red-500 mr-2" />
                              <span className="font-medium text-red-700">Error</span>
                            </div>
                            <div className="text-sm text-red-600">
                              {log.error_message}
                            </div>
                          </div>
                        )}

                        <div className="text-xs text-muted-foreground">
                          Creado: {formatDate(log.created_at)}
                        </div>
                      </div>
                    </>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </CardContent>
    </Card>
  );
};