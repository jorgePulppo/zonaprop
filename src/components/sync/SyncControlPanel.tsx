import { useState, useEffect } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Separator } from '@/components/ui/separator';
import { Label } from '@/components/ui/label';
import { 
  Play, 
  Download, 
  Merge, 
  Settings,
  Database,
  Clock,
  Timer,
  Power,
  AlertCircle,
  CheckCircle2,
  Loader2
} from 'lucide-react';
import { pulppoService } from '@/lib/supabase-zp';
import { useToast } from '@/hooks/use-toast';

interface SyncOperation {
  type: 'health' | 'import' | 'merge';
  label: string;
  description: string;
  icon: React.ReactNode;
  action: () => Promise<void>;
  loading: boolean;
  result?: any;
}

export const SyncControlPanel = () => {
  const [operations, setOperations] = useState<Record<string, boolean>>({
    health: false,
    import: false,
    merge: false
  });
  const [results, setResults] = useState<Record<string, any>>({});
  const [schedulerStatus, setSchedulerStatus] = useState<any>(null);
  const { toast } = useToast();

  const setOperationLoading = (operation: string, loading: boolean) => {
    setOperations(prev => ({ ...prev, [operation]: loading }));
  };

  const setOperationResult = (operation: string, result: any) => {
    setResults(prev => ({ ...prev, [operation]: result }));
  };

  const getScheduleDescription = (schedule: string | null) => {
    if (!schedule) return 'Configuración de schedule no disponible';
    
    switch (schedule) {
      case '* * * * *':
        return 'Ejecuta cada minuto automáticamente';
      case '*/2 * * * *':
        return 'Ejecuta cada 2 minutos automáticamente';
      case '*/5 * * * *':
        return 'Ejecuta cada 5 minutos automáticamente';
      case '*/10 * * * *':
        return 'Ejecuta cada 10 minutos automáticamente';
      case '*/15 * * * *':
        return 'Ejecuta cada 15 minutos automáticamente';
      case '*/30 * * * *':
        return 'Ejecuta cada 30 minutos automáticamente';
      case '0 * * * *':
        return 'Ejecuta cada hora automáticamente';
      case '0 */2 * * *':
        return 'Ejecuta cada 2 horas automáticamente';
      case '0 */3 * * *':
        return 'Ejecuta cada 3 horas automáticamente';
      case '0 */6 * * *':
        return 'Ejecuta cada 6 horas automáticamente';
      case '0 */12 * * *':
        return 'Ejecuta cada 12 horas automáticamente';
      case '0 0 * * *':
        return 'Ejecuta diariamente automáticamente';
      default:
        return `Programación personalizada: ${schedule}`;
    }
  };

  const handleHealthCheck = async () => {
    setOperationLoading('health', true);
    try {
      const result = await pulppoService.healthCheck();
      setOperationResult('health', result);
      
      toast({
        title: "Health Check Completado",
        description: `${result.total_properties || 0} propiedades detectadas`,
      });
    } catch (error) {
      console.error('Health check failed:', error);
      setOperationResult('health', { success: false, error: error instanceof Error ? error.message : 'Error desconocido' });
      toast({
        title: "Error en Health Check",
        description: error instanceof Error ? error.message : "Error desconocido",
        variant: "destructive"
      });
    } finally {
      setOperationLoading('health', false);
    }
  };

  const handleImport = async () => {
    setOperationLoading('import', true);
    try {
      const result = await pulppoService.importPropertiesV3({
        dry_run: false,
        batch_size: 100,
        concurrency: 5
      });
      
      setOperationResult('import', result);
      
      toast({
        title: "Import Completado",
        description: `Run ID: ${result.run_id}`,
      });
    } catch (error) {
      console.error('Import failed:', error);
      setOperationResult('import', { success: false, error: error instanceof Error ? error.message : 'Error desconocido' });
      toast({
        title: "Error en Import",
        description: error instanceof Error ? error.message : "Error desconocido",
        variant: "destructive"
      });
    } finally {
      setOperationLoading('import', false);
    }
  };

  const handleMerge = async () => {
    const importResult = results.import;
    if (!importResult?.run_id) {
      toast({
        title: "Error",
        description: "Primero debes ejecutar un import exitoso",
        variant: "destructive"
      });
      return;
    }

    setOperationLoading('merge', true);
    try {
      const result = await pulppoService.mergeToFinal(importResult.run_id);
      setOperationResult('merge', result);
      
      toast({
        title: "Merge Completado",
        description: "Datos sincronizados a tabla final",
      });
    } catch (error) {
      console.error('Merge failed:', error);
      setOperationResult('merge', { success: false, error: error instanceof Error ? error.message : 'Error desconocido' });
      toast({
        title: "Error en Merge",
        description: error instanceof Error ? error.message : "Error desconocido",
        variant: "destructive"
      });
    } finally {
      setOperationLoading('merge', false);
    }
  };

  const handleResetSystem = async () => {
    setOperationLoading('reset', true);
    try {
      const result = await pulppoService.resetSystem();
      setOperationResult('reset', result);
      
      // Clear all other results since system was reset
      setResults({ reset: result });
      
      toast({
        title: "Sistema Reseteado",
        description: `${result.total_deleted || 0} registros eliminados`,
      });
    } catch (error) {
      console.error('Reset failed:', error);
      setOperationResult('reset', { success: false, error: error instanceof Error ? error.message : 'Error desconocido' });
      toast({
        title: "Error en Reset",
        description: error instanceof Error ? error.message : "Error desconocido",
        variant: "destructive"
      });
    } finally {
      setOperationLoading('reset', false);
    }
  };

  const checkSchedulerStatus = async () => {
    setLoadingScheduler(true);
    try {
      const { data, error } = await supabase.rpc('get_sync_schedule_status');
      if (error) throw error;
      setSchedulerStatus(data?.[0] || null);
      setAutoSyncEnabled(data?.[0]?.active || false);
    } catch (error) {
      console.error('Error checking scheduler status:', error);
    } finally {
      setLoadingScheduler(false);
    }
  };

  const testMerge = async () => {
    setOperationLoading('merge', true);
    try {
      console.log('🔄 Testing merge operation with latest staging data...');
      
      // Get latest run_id from staging using RPC function
      const { data: latestRunId, error: runError } = await supabase
        .rpc('zp_get_latest_run_id');
      
      if (runError) {
        throw new Error(`Database error: ${runError.message}`);
      }
      
      if (!latestRunId) {
        throw new Error('No staging data found - run import first');
      }
      
      console.log(`Testing merge with run_id: ${latestRunId}`);
      
      // Call merge RPC directly (same as scheduler does)
      const { data: mergeResults, error: mergeError } = await supabase
        .rpc('zp_merge_staging_to_final', { p_run_id: latestRunId });

      if (mergeError) {
        throw new Error(`Merge failed: ${mergeError.message}`);
      }

      const result = mergeResults?.[0];
      if (!result) {
        throw new Error('No merge results returned');
      }
      
      console.log('Merge test result:', result);
      
      toast({
        title: "Test Merge Exitoso", 
        description: `${result.new_properties || 0} nuevas, ${result.updated_properties || 0} actualizadas`,
        variant: "default"
      });
      
      setResults(prev => ({ ...prev, testMerge: { success: true, ...result } }));
    } catch (error) {
      console.error('Error testing merge:', error);
      toast({
        title: "Error",
        description: error.message || "Error al ejecutar merge de prueba", 
        variant: "destructive"
      });
      setResults(prev => ({ ...prev, testMerge: { success: false, error: error.message } }));
    } finally {
      setOperationLoading('merge', false);
    }
  };

  const testScheduler = async () => {
    setOperationLoading('scheduler', true);
    try {
      console.log('🚀 Testing sync scheduler...');
      const { data, error } = await supabase.functions.invoke('sync-scheduler', {
        body: { test: true, manual: true }
      });
      
      if (error) {
        console.error('Scheduler error details:', error);
        throw error;
      }
      
      toast({
        title: "Test Scheduler Exitoso",
        description: `Duración: ${data.duration_ms}ms | Propiedades: ${data.summary?.total_properties || 0}`,
        variant: "default"
      });
      
      setResults(prev => ({ ...prev, scheduler: data }));
    } catch (error) {
      console.error('Error testing scheduler:', error);
      toast({
        title: "Error",
        description: error.message || "Error al ejecutar scheduler de prueba",
        variant: "destructive"
      });
      setResults(prev => ({ ...prev, scheduler: { error: error.message, timestamp: new Date().toISOString() } }));
    } finally {
      setOperationLoading('scheduler', false);
    }
  };

  const syncOperations: SyncOperation[] = [
    {
      type: 'health',
      label: 'Health Check',
      description: 'Verificar conectividad y estado de Pulppo API',
      icon: <CheckCircle2 className="h-4 w-4" />,
      action: handleHealthCheck,
      loading: operations.health,
      result: results.health
    },
    {
      type: 'import',
      label: 'Import Properties',
      description: 'Importar propiedades desde Pulppo a staging',
      icon: <Download className="h-4 w-4" />,
      action: handleImport,
      loading: operations.import,
      result: results.import
    },
    {
      type: 'merge',
      label: 'Merge to Final',
      description: 'Sincronizar datos de staging a tabla final',
      icon: <Merge className="h-4 w-4" />,
      action: handleMerge,
      loading: operations.merge,
      result: results.merge
    }
  ];

  const getResultBadge = (result: any) => {
    if (!result) return null;
    
    if (result.success) {
      return <Badge variant="default" className="bg-green-100 text-green-800">Exitoso</Badge>;
    } else {
      return <Badge variant="destructive">Error</Badge>;
    }
  };

  const formatResult = (operation: SyncOperation) => {
    const result = operation.result;
    if (!result) return null;

    if (!result.success) {
      return (
        <div className="mt-2 p-2 rounded bg-red-50 border border-red-200">
          <div className="flex items-center text-red-700 text-sm">
            <AlertCircle className="h-4 w-4 mr-1" />
            Error: {result.error}
          </div>
        </div>
      );
    }

    switch (operation.type) {
      case 'health':
        return (
          <div className="mt-2 grid grid-cols-2 gap-2 text-sm">
            <div>Propiedades: {result.total_properties || 0}</div>
            {result.fetch_duration_ms && (
              <div>Duración: {Math.round(result.fetch_duration_ms)}ms</div>
            )}
          </div>
        );
      
      case 'import':
        return (
          <div className="mt-2 space-y-1 text-sm">
            <div>Run ID: <code className="text-xs bg-gray-100 px-1 rounded">{result.run_id}</code></div>
            {result.metrics && (
              <div className="grid grid-cols-2 gap-2">
                <div>Total: {result.metrics.total_processed || 0}</div>
                <div>Nuevos: {result.metrics.new_properties || 0}</div>
              </div>
            )}
          </div>
        );
        
      case 'merge':
        return (
          <div className="mt-2 space-y-1 text-sm">
            {result.merge_results && (
              <div className="grid grid-cols-2 gap-2">
                <div>Nuevos: {result.merge_results.new_properties || 0}</div>
                <div>Actualizados: {result.merge_results.updated_properties || 0}</div>
              </div>
            )}
          </div>
        );
        
      default:
        return null;
    }
  };

  // Load scheduler status on mount
  useEffect(() => {
    checkSchedulerStatus();
  }, []);

  return (
    <Card>
      <CardHeader className="pb-4">
        <CardTitle className="flex items-center">
          <Settings className="h-5 w-5 mr-2" />
          Panel de Control de Sync
        </CardTitle>
        <CardDescription>
          Gestiona operaciones de sincronización manual y automática
        </CardDescription>
      </CardHeader>

      <CardContent className="space-y-4">
        {/* Sección: Automatización */}
        <div className="space-y-3">
          <div className="flex items-center">
            <Timer className="h-4 w-4 text-green-600 mr-2" />
            <h3 className="font-medium text-sm">Automatización</h3>
          </div>

          <Card className={`border-l-4 ${schedulerStatus?.active ? 'border-l-green-500 bg-green-50/50' : 'border-l-gray-300'}`}>
            <CardContent className="p-3 space-y-3">
              <div className="flex items-center justify-between">
                <div className="space-y-1">
                  <div className="flex items-center gap-2">
                    <Label htmlFor="scheduler-status" className="text-xs font-medium">
                      Sincronización Automática
                    </Label>
                    <div className="flex items-center">
                      <Power className={`h-3 w-3 ${schedulerStatus?.active ? 'text-green-500' : 'text-gray-400'}`} />
                      <span className="ml-1 text-xs font-medium">
                        {schedulerStatus?.active ? 'ACTIVO' : 'INACTIVO'}
                      </span>
                    </div>
                  </div>
                  {schedulerStatus && (
                    <div className="text-xs text-muted-foreground">
                      Programación: {schedulerStatus.schedule}
                    </div>
                  )}
                </div>
                <div className="space-x-2">
                  <Button
                    size="sm"
                    variant="outline"
                    onClick={testMerge}
                    disabled={operations.merge}
                    className="h-8 px-2"
                  >
                    {operations.merge ? (
                      <Loader2 className="h-3 w-3 animate-spin mr-1" />
                    ) : (
                      <Merge className="h-3 w-3 mr-1" />
                    )}
                    Test Merge
                  </Button>
                  <Button
                    size="sm"
                    variant="outline"
                    onClick={testScheduler}
                    disabled={operations.scheduler}
                    className="h-8 px-2"
                  >
                    {operations.scheduler ? (
                      <Loader2 className="h-3 w-3 animate-spin mr-1" />
                    ) : (
                      <Play className="h-3 w-3 mr-1" />
                    )}
                    Test Full
                  </Button>
                </div>
              </div>

              {results.scheduler && (
                <div className="text-xs bg-white p-2 rounded border space-y-1">
                  <div className="text-green-700 font-medium">✓ Último test exitoso</div>
                  <div className="text-muted-foreground">
                    Duración: {results.scheduler.duration_ms}ms | 
                    Propiedades: {results.scheduler.summary?.total_properties || 0}
                  </div>
                </div>
              )}

              <div className="text-xs text-blue-700 bg-blue-50 rounded p-2">
                <div className="flex items-center">
                  <Clock className="h-3 w-3 mr-1" />
                  <span className="font-medium">
                    {getScheduleDescription(schedulerStatus?.schedule)}
                  </span>
                </div>
              </div>
            </CardContent>
          </Card>
        </div>

        <Separator />

        {/* Sección: Operaciones Manuales */}
        <div className="space-y-3">
          <div className="flex items-center">
            <Play className="h-4 w-4 text-primary mr-2" />
            <h3 className="font-medium text-sm">Operaciones Manuales</h3>
          </div>
          
          <div className="grid gap-2">
            {syncOperations.map((operation) => (
              <Card key={operation.type} className="border-l-4 border-l-primary/20">
                <CardContent className="p-2">
                  <div className="flex items-center justify-between">
                    <div className="space-y-1 flex-1">
                      <div className="flex items-center gap-2">
                        {operation.icon}
                        <span className="font-medium text-xs">{operation.label}</span>
                        {getResultBadge(operation.result)}
                      </div>
                      {formatResult(operation)}
                    </div>
                    
                    <Button
                      onClick={operation.action}
                      disabled={operation.loading || (operation.type === 'merge' && !results.import?.success)}
                      size="sm"
                      className="ml-4 h-8"
                    >
                      {operation.loading ? (
                        <>
                          <Loader2 className="mr-1 h-3 w-3 animate-spin" />
                          <span className="text-xs">...</span>
                        </>
                      ) : (
                        <>
                          {operation.icon}
                          <span className="ml-1 text-xs">Ejecutar</span>
                        </>
                      )}
                    </Button>
                  </div>
                </CardContent>
              </Card>
            ))}
          </div>
        </div>

      </CardContent>
    </Card>
  );
};