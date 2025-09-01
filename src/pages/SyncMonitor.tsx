import { SyncStatusMonitor } from '@/components/sync/SyncStatusMonitor';
import { SyncHistoryLog } from '@/components/sync/SyncHistoryLog';
import { SyncControlPanel } from '@/components/sync/SyncControlPanel';
import { PropertyChangesView } from '@/components/sync/PropertyChangesView';
import { NewServerBanner } from '@/components/NewServerBanner';

import { AppHeader } from '@/components/AppHeader';

export default function SyncMonitor() {
  return (
    <div className="min-h-screen bg-background">
      <AppHeader />
      
      <div className="container mx-auto p-6 space-y-6">
        <div className="flex items-center justify-between">
          <div>
            <h1 className="text-3xl font-bold">Monitor de Sincronización</h1>
            <p className="text-muted-foreground">
              Monitorea y controla el proceso de sincronización con Pulppo
            </p>
          </div>
        </div>

        {/* Banner del nuevo servidor optimizado */}
        <NewServerBanner />

        <div className="grid grid-cols-1 gap-6">
          
          {/* Fila 1: Estado + Panel de Control */}
          <div className="grid grid-cols-2 gap-6">
            <div className="space-y-4">
              <SyncStatusMonitor />
              <SyncControlPanel />
            </div>
            
            {/* Columna Derecha: Historial */}
            <div>
              <SyncHistoryLog />
            </div>
          </div>
          
          {/* Fila 2: Cambios de Propiedades */}
          <div className="grid grid-cols-1 gap-6">
            <PropertyChangesView />
          </div>
        </div>
      </div>
    </div>
  );
}