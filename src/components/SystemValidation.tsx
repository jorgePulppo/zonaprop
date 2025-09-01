import { useState } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Separator } from '@/components/ui/separator';
import { 
  CheckCircle2, 
  XCircle, 
  Clock, 
  AlertTriangle,
  Loader2,
  Play,
  Database,
  Merge,
  Calendar,
  Lock,
  Settings
} from 'lucide-react';
import { supabase } from '@/integrations/supabase/client';
import { pulppoService } from '@/lib/supabase-zp';
import { useToast } from '@/hooks/use-toast';

interface ValidationTest {
  id: string;
  name: string;
  description: string;
  icon: React.ReactNode;
  status: 'pending' | 'running' | 'success' | 'error';
  result?: any;
  error?: string;
  duration?: number;
}

export const SystemValidation = () => {
  const [tests, setTests] = useState<ValidationTest[]>([
    {
      id: 'lock-system',
      name: 'Sistema de Locks',
      description: 'Verificar acquire/release de locks',
      icon: <Lock className="h-4 w-4" />,
      status: 'pending'
    },
    {
      id: 'health-check',
      name: 'Health Check',
      description: 'Conectividad con Pulppo API',
      icon: <CheckCircle2 className="h-4 w-4" />,
      status: 'pending'
    },
    {
      id: 'import-test',
      name: 'Import Properties',
      description: 'Importar propiedades a staging',
      icon: <Database className="h-4 w-4" />,
      status: 'pending'
    },
    {
      id: 'merge-test',
      name: 'Merge to Final',
      description: 'Sincronizar staging → final',
      icon: <Merge className="h-4 w-4" />,
      status: 'pending'
    },
    {
      id: 'scheduler-test',
      name: 'Full Scheduler',
      description: 'Proceso completo automático',
      icon: <Calendar className="h-4 w-4" />,
      status: 'pending'
    }
  ]);
  
  const [isRunning, setIsRunning] = useState(false);
  const [overallResult, setOverallResult] = useState<'pending' | 'success' | 'partial' | 'error'>('pending');
  const { toast } = useToast();

  const updateTestStatus = (testId: string, updates: Partial<ValidationTest>) => {
    setTests(prev => prev.map(test => 
      test.id === testId ? { ...test, ...updates } : test
    ));
  };

  const runTest = async (test: ValidationTest): Promise<boolean> => {
    const startTime = Date.now();
    updateTestStatus(test.id, { status: 'running' });

    try {
      let result;

      switch (test.id) {
        case 'lock-system':
          // Test lock acquire/release
          const { data: acquireData, error: acquireError } = await supabase.rpc('zp_lock_acquire', { p_force: false });
          if (acquireError) throw new Error(`Lock acquire failed: ${acquireError.message}`);
          if (!acquireData || typeof acquireData !== 'object' || !('success' in acquireData)) throw new Error('Invalid acquire response');
          if (!(acquireData as any).success) throw new Error('Could not acquire lock');
          
          const { data: releaseData, error: releaseError } = await supabase.rpc('zp_lock_release');
          if (releaseError) throw new Error(`Lock release failed: ${releaseError.message}`);
          if (!releaseData || typeof releaseData !== 'object' || !('success' in releaseData)) throw new Error('Invalid release response');
          if (!(releaseData as any).success) throw new Error('Could not release lock');
          
          result = { acquired: true, released: true };
          break;

        case 'health-check':
          result = await pulppoService.healthCheck();
          if (!result.success) throw new Error('Health check failed');
          break;

        case 'import-test':
          result = await pulppoService.importPropertiesV3({
            dry_run: true,  // Use dry run for testing
            batch_size: 10,
            concurrency: 1
          });
          if (!result.success) throw new Error('Import test failed');
          break;

        case 'merge-test':
          // Get latest run_id
          const { data: latestRunId, error: runError } = await supabase.rpc('zp_get_latest_run_id');
          if (runError) throw new Error(`Could not get run_id: ${runError.message}`);
          if (!latestRunId) throw new Error('No staging data available');
          
          // Test merge with existing data
          const { data: mergeResults, error: mergeError } = await supabase
            .rpc('zp_merge_staging_to_final', { p_run_id: latestRunId });
          if (mergeError) throw new Error(`Merge failed: ${mergeError.message}`);
          
          result = mergeResults?.[0] || {};
          break;

        case 'scheduler-test':
          const { data: schedulerData, error: schedulerError } = await supabase.functions.invoke('sync-scheduler', {
            body: { test: true }
          });
          if (schedulerError) throw new Error(`Scheduler failed: ${schedulerError.message}`);
          
          result = schedulerData;
          break;

        default:
          throw new Error(`Unknown test: ${test.id}`);
      }

      const duration = Date.now() - startTime;
      updateTestStatus(test.id, { 
        status: 'success', 
        result, 
        duration,
        error: undefined
      });
      
      return true;
    } catch (error) {
      const duration = Date.now() - startTime;
      const errorMessage = error instanceof Error ? error.message : 'Unknown error';
      
      updateTestStatus(test.id, { 
        status: 'error', 
        error: errorMessage,
        duration
      });
      
      return false;
    }
  };

  const runAllTests = async () => {
    setIsRunning(true);
    setOverallResult('pending');
    
    let successCount = 0;
    const totalTests = tests.length;

    for (const test of tests) {
      const success = await runTest(test);
      if (success) successCount++;
      
      // Small delay between tests
      await new Promise(resolve => setTimeout(resolve, 500));
    }

    // Determine overall result
    if (successCount === totalTests) {
      setOverallResult('success');
      toast({
        title: "✅ Validación Completa",
        description: `Todos los ${totalTests} tests pasaron exitosamente`,
        variant: "default"
      });
    } else if (successCount > 0) {
      setOverallResult('partial');
      toast({
        title: "⚠️ Validación Parcial",
        description: `${successCount}/${totalTests} tests exitosos`,
        variant: "destructive"
      });
    } else {
      setOverallResult('error');
      toast({
        title: "❌ Validación Fallida",
        description: "Ningún test fue exitoso",
        variant: "destructive"
      });
    }

    setIsRunning(false);
  };

  const getStatusIcon = (status: ValidationTest['status']) => {
    switch (status) {
      case 'running':
        return <Loader2 className="h-4 w-4 animate-spin text-blue-500" />;
      case 'success':
        return <CheckCircle2 className="h-4 w-4 text-green-500" />;
      case 'error':
        return <XCircle className="h-4 w-4 text-red-500" />;
      default:
        return <Clock className="h-4 w-4 text-gray-400" />;
    }
  };

  const getStatusBadge = (status: ValidationTest['status']) => {
    switch (status) {
      case 'running':
        return <Badge variant="outline" className="text-blue-600">Ejecutando</Badge>;
      case 'success':
        return <Badge className="bg-green-100 text-green-800">Exitoso</Badge>;
      case 'error':
        return <Badge variant="destructive">Error</Badge>;
      default:
        return <Badge variant="outline" className="text-gray-500">Pendiente</Badge>;
    }
  };

  const formatResult = (test: ValidationTest) => {
    if (!test.result) return null;

    const commonInfo = test.duration ? (
      <div className="text-xs text-muted-foreground">
        Duración: {test.duration}ms
      </div>
    ) : null;

    switch (test.id) {
      case 'health-check':
        return (
          <div className="mt-1 text-xs space-y-1">
            <div>Propiedades: {test.result.total_properties || 0}</div>
            {commonInfo}
          </div>
        );
      case 'import-test':
        return (
          <div className="mt-1 text-xs space-y-1">
            <div>Run ID: {test.result.run_id?.slice(0, 8)}...</div>
            <div>Dry run: {test.result.dry_run ? 'Sí' : 'No'}</div>
            {commonInfo}
          </div>
        );
      case 'merge-test':
        return (
          <div className="mt-1 text-xs space-y-1">
            <div>Nuevas: {test.result.new_properties || 0} | Actualizadas: {test.result.updated_properties || 0}</div>
            {commonInfo}
          </div>
        );
      case 'scheduler-test':
        return (
          <div className="mt-1 text-xs space-y-1">
            <div>Propiedades: {test.result.summary?.total_properties || 0}</div>
            {commonInfo}
          </div>
        );
      default:
        return commonInfo;
    }
  };

  const getOverallBadge = () => {
    switch (overallResult) {
      case 'success':
        return <Badge className="bg-green-100 text-green-800 text-lg px-3 py-1">✅ SISTEMA VALIDADO</Badge>;
      case 'partial':
        return <Badge variant="outline" className="text-yellow-600 text-lg px-3 py-1">⚠️ VALIDACIÓN PARCIAL</Badge>;
      case 'error':
        return <Badge variant="destructive" className="text-lg px-3 py-1">❌ VALIDACIÓN FALLIDA</Badge>;
      default:
        return <Badge variant="outline" className="text-lg px-3 py-1">⏳ VALIDACIÓN PENDIENTE</Badge>;
    }
  };

  return (
    <Card>
      <CardHeader className="pb-4">
        <CardTitle className="flex items-center justify-between">
          <div className="flex items-center">
            <Settings className="h-5 w-5 mr-2" />
            Validación Exhaustiva del Sistema
          </div>
          {getOverallBadge()}
        </CardTitle>
        <CardDescription>
          FASE 5: Testing integral de todas las funcionalidades implementadas
        </CardDescription>
      </CardHeader>

      <CardContent className="space-y-4">
        <div className="flex justify-between items-center">
          <Button 
            onClick={runAllTests} 
            disabled={isRunning}
            size="lg"
            className="flex items-center gap-2"
          >
            {isRunning ? (
              <>
                <Loader2 className="h-4 w-4 animate-spin" />
                Ejecutando Tests...
              </>
            ) : (
              <>
                <Play className="h-4 w-4" />
                Ejecutar Validación Completa
              </>
            )}
          </Button>
          
          <div className="text-sm text-muted-foreground">
            {tests.filter(t => t.status === 'success').length} / {tests.length} tests exitosos
          </div>
        </div>

        <Separator />

        <div className="space-y-2">
          {tests.map((test) => (
            <Card key={test.id} className={`border-l-4 ${
              test.status === 'success' ? 'border-l-green-500' :
              test.status === 'error' ? 'border-l-red-500' :
              test.status === 'running' ? 'border-l-blue-500' :
              'border-l-gray-300'
            }`}>
              <CardContent className="p-3">
                <div className="flex items-start justify-between">
                  <div className="flex-1">
                    <div className="flex items-center gap-2 mb-1">
                      {getStatusIcon(test.status)}
                      <span className="font-medium text-sm">{test.name}</span>
                      {getStatusBadge(test.status)}
                    </div>
                    <div className="text-xs text-muted-foreground mb-2">
                      {test.description}
                    </div>
                    
                    {test.error && (
                      <div className="text-xs bg-red-50 text-red-700 p-2 rounded border border-red-200">
                        <div className="flex items-center">
                          <AlertTriangle className="h-3 w-3 mr-1" />
                          {test.error}
                        </div>
                      </div>
                    )}
                    
                    {formatResult(test)}
                  </div>
                  
                  <Button
                    size="sm"
                    variant="outline"
                    onClick={() => runTest(test)}
                    disabled={isRunning || test.status === 'running'}
                    className="ml-2"
                  >
                    {test.status === 'running' ? (
                      <Loader2 className="h-3 w-3 animate-spin" />
                    ) : (
                      <Play className="h-3 w-3" />
                    )}
                  </Button>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      </CardContent>
    </Card>
  );
};