import { useState, useEffect } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { 
  Activity, 
  CheckCircle2, 
  Pause,
  RefreshCw
} from 'lucide-react';
import { syncLockService } from '@/lib/supabase-zp';
import { useToast } from '@/hooks/use-toast';

interface SyncStatus {
  isLocked: boolean;
  lockedBy: string | null;
  lockedAt: string | null;
  duration?: number;
}

export const SyncStatusMonitor = () => {
  const [syncStatus, setSyncStatus] = useState<SyncStatus>({
    isLocked: false,
    lockedBy: null,
    lockedAt: null
  });
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const { toast } = useToast();

  const fetchSyncStatus = async () => {
    try {
      const statusResult = await syncLockService.getLockStatus();
      
      setSyncStatus({
        isLocked: statusResult.locked,
        lockedBy: statusResult.lock?.locked_by || null,
        lockedAt: statusResult.lock?.locked_at || null,
        duration: statusResult.lock?.locked_at 
          ? Math.floor((Date.now() - new Date(statusResult.lock.locked_at).getTime()) / 1000)
          : undefined
      });
    } catch (error) {
      console.error('Error fetching sync status:', error);
      toast({
        title: "Error",
        description: "No se pudo obtener el estado del sync",
        variant: "destructive"
      });
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  };

  const handleRefresh = async () => {
    setRefreshing(true);
    await fetchSyncStatus();
  };

  const handleForceStop = async () => {
    try {
      await syncLockService.releaseLock();
      toast({
        title: "Sync Detenido",
        description: "El proceso de sincronización ha sido detenido"
      });
      await fetchSyncStatus();
    } catch (error) {
      toast({
        title: "Error",
        description: "No se pudo detener el sync",
        variant: "destructive"
      });
    }
  };

  useEffect(() => {
    fetchSyncStatus();
  }, []);

  const getStatusIcon = () => {
    if (syncStatus.isLocked) {
      return <Activity className="h-5 w-5 animate-pulse text-blue-500" />;
    }
    return <CheckCircle2 className="h-5 w-5 text-green-500" />;
  };

  const getStatusBadge = () => {
    if (syncStatus.isLocked) {
      return (
        <Badge variant="secondary" className="bg-blue-100 text-blue-800">
          <Activity className="h-3 w-3 mr-1" />
          En Proceso
        </Badge>
      );
    }
    return (
      <Badge variant="default" className="bg-green-100 text-green-800">
        <CheckCircle2 className="h-3 w-3 mr-1" />
        Disponible
      </Badge>
    );
  };

  const formatDuration = (seconds: number) => {
    const hours = Math.floor(seconds / 3600);
    const minutes = Math.floor((seconds % 3600) / 60);
    const secs = seconds % 60;
    
    if (hours > 0) return `${hours}h ${minutes}m ${secs}s`;
    if (minutes > 0) return `${minutes}m ${secs}s`;
    return `${secs}s`;
  };

  if (loading) {
    return (
      <Card>
        <CardContent className="flex items-center justify-center py-6">
          <RefreshCw className="h-6 w-6 animate-spin mr-2" />
          <span>Cargando estado del sync...</span>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card>
      <CardHeader className="pb-3">
        <CardTitle className="flex items-center justify-between text-base">
          <div className="flex items-center">
            {getStatusIcon()}
            <span className="ml-2">Estado del Sync</span>
          </div>
          <div className="flex items-center space-x-2">
            {getStatusBadge()}
            <Button
              variant="outline"
              size="sm"
              onClick={handleRefresh}
              disabled={refreshing}
              className="h-8 w-8 p-0"
            >
              <RefreshCw className={`h-3 w-3 ${refreshing ? 'animate-spin' : ''}`} />
            </Button>
          </div>
        </CardTitle>
      </CardHeader>

      <CardContent className="pt-0">
        {syncStatus.isLocked ? (
          <div className="flex items-center justify-between">
            <div className="text-sm">
              <div className="font-medium text-blue-600 text-xs">Sincronización Activa</div>
              <div className="text-muted-foreground text-xs">
                Por: {syncStatus.lockedBy || 'Sistema'}
                {syncStatus.duration && ` • ${formatDuration(syncStatus.duration)}`}
              </div>
            </div>
            <Button
              variant="outline"
              size="sm"
              onClick={handleForceStop}
              className="text-red-600 border-red-200 hover:bg-red-50 h-8"
            >
              <Pause className="h-3 w-3 mr-1" />
              <span className="text-xs">Detener</span>
            </Button>
          </div>
        ) : (
          <div className="text-center py-2">
            <div className="text-sm font-medium text-green-600 mb-1">
              Sistema Disponible
            </div>
            <div className="text-xs text-muted-foreground">
              Listo para sincronización
            </div>
          </div>
        )}
      </CardContent>
    </Card>
  );
};