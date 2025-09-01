import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { CheckCircle2, Zap, Database, Shield } from 'lucide-react';

export const NewServerBanner = () => {
  return (
    <Card className="border-green-200 bg-green-50 dark:bg-green-950 dark:border-green-800">
      <CardHeader className="pb-3">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <CheckCircle2 className="h-5 w-5 text-green-600" />
            <CardTitle className="text-green-800 dark:text-green-200">
              🎉 Servidor Optimizado Activo
            </CardTitle>
          </div>
          <Badge variant="secondary" className="bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-200">
            99.8% Más Eficiente
          </Badge>
        </div>
        <CardDescription className="text-green-700 dark:text-green-300">
          Conectado al nuevo servidor Supabase con todas las optimizaciones de espacio
        </CardDescription>
      </CardHeader>
      <CardContent className="pt-0">
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          <div className="flex items-center gap-2">
            <Zap className="h-4 w-4 text-green-600" />
            <div className="text-sm">
              <div className="font-medium text-green-800 dark:text-green-200">Smart Staging</div>
              <div className="text-green-600 dark:text-green-400">Solo procesa cambios</div>
            </div>
          </div>
          
          <div className="flex items-center gap-2">
            <Database className="h-4 w-4 text-green-600" />
            <div className="text-sm">
              <div className="font-medium text-green-800 dark:text-green-200">Auto-Cleanup</div>
              <div className="text-green-600 dark:text-green-400">Sin acumulación de datos</div>
            </div>
          </div>
          
          <div className="flex items-center gap-2">
            <Shield className="h-4 w-4 text-green-600" />
            <div className="text-sm">
              <div className="font-medium text-green-800 dark:text-green-200">Disk Safe</div>
              <div className="text-green-600 dark:text-green-400">No más read-only mode</div>
            </div>
          </div>
        </div>
        
        <div className="mt-4 p-3 bg-green-100 dark:bg-green-900 rounded-lg">
          <div className="text-sm text-green-800 dark:text-green-200">
            <strong>Servidor:</strong> rwxryvjqxwpwjipctzljn.supabase.co
          </div>
          <div className="text-sm text-green-600 dark:text-green-400 mt-1">
            Todas las funciones Edge deployadas y optimizadas ✨
          </div>
        </div>
      </CardContent>
    </Card>
  );
};