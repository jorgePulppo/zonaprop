import { useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Loader2, Download, FileText, Settings } from "lucide-react";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Switch } from "@/components/ui/switch";
import { supabase } from "@/integrations/supabase/client";
import { useToast } from "@/hooks/use-toast";

export const ImportCard = () => {
  const [isImporting, setIsImporting] = useState(false);
  const [importResult, setImportResult] = useState<any>(null);
  const [batchSize, setBatchSize] = useState(50);
  const [concurrency, setConcurrency] = useState(2);
  const [dryRun, setDryRun] = useState(false); // Cambiado a false por defecto
  const { toast } = useToast();

  const runImport = async () => {
    setIsImporting(true);
    setImportResult(null);
    
    try {
      const { data, error } = await supabase.functions.invoke('pulppo-import-v2', {
        body: {
          dry_run: dryRun,
          batch_size: batchSize,
          concurrency: concurrency,
          force: false
        }
      });
      
      if (error) throw error;
      
      setImportResult(data);
      
      toast({
        title: dryRun ? "Dry Run Completado" : "Import Completado", 
        description: data.message,
        variant: data.success ? "default" : "destructive"
      });
      
    } catch (error) {
      console.error('Import failed:', error);
      const errorMsg = error instanceof Error ? error.message : "Error desconocido";
      setImportResult({ success: false, error: errorMsg });
      
      toast({
        title: "Error en Import",
        description: errorMsg,
        variant: "destructive"
      });
    } finally {
      setIsImporting(false);
    }
  };

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center gap-2">
          <Download className="h-5 w-5" />
          Importar desde Pulppo
        </CardTitle>
      </CardHeader>
      <CardContent className="space-y-6">
        {/* Configuration */}
        <div className="space-y-4">
          <div className="bg-muted/30 rounded-lg p-4">
            <div className="flex items-center justify-between mb-2">
              <Label htmlFor="dry-run" className="flex items-center gap-2 font-medium">
                <FileText className="h-4 w-4" />
                Modo Simulación (Dry Run)
              </Label>
              <Switch
                id="dry-run"
                checked={dryRun}
                onCheckedChange={setDryRun}
              />
            </div>
            <div className="text-sm text-muted-foreground">
              {dryRun ? (
                <div className="space-y-1">
                  <div className="text-orange-600 font-medium">⚠️ Modo simulación activado</div>
                  <div>Solo validará datos sin guardar cambios en la base de datos. Útil para probar configuraciones.</div>
                </div>
              ) : (
                <div className="space-y-1">
                  <div className="text-green-600 font-medium">✅ Importación real</div>
                  <div>Los datos se guardarán en la base de datos y se generarán las tareas correspondientes.</div>
                </div>
              )}
            </div>
          </div>

          <div className="grid grid-cols-2 gap-4">
            <div className="space-y-2">
              <Label htmlFor="batch-size">Tamaño de Lote</Label>
              <Input
                id="batch-size"
                type="number"
                value={batchSize}
                onChange={(e) => setBatchSize(Number(e.target.value))}
                min={25}
                max={200}
                step={25}
              />
              <div className="text-xs text-muted-foreground">
                Propiedades por lote (25-200)
              </div>
            </div>
            <div className="space-y-2">
              <Label htmlFor="concurrency">Concurrencia</Label>
              <Input
                id="concurrency"
                type="number"
                value={concurrency}
                onChange={(e) => setConcurrency(Number(e.target.value))}
                min={1}
                max={4}
              />
              <div className="text-xs text-muted-foreground">
                Lotes paralelos (1-4)
              </div>
            </div>
          </div>
        </div>

        {/* Import Button */}
        <Button 
          onClick={runImport} 
          disabled={isImporting}
          className="w-full"
          variant={dryRun ? "outline" : "default"}
        >
          {isImporting ? (
            <>
              <Loader2 className="mr-2 h-4 w-4 animate-spin" />
              {dryRun ? "Ejecutando simulación..." : "Importando propiedades..."}
            </>
          ) : (
            <>
              {dryRun ? (
                <>
                  <FileText className="mr-2 h-4 w-4" />
                  Ejecutar Simulación
                </>
              ) : (
                <>
                  <Download className="mr-2 h-4 w-4" />
                  Importar Propiedades
                </>
              )}
            </>
          )}
        </Button>

        {dryRun && (
          <div className="bg-orange-50 border border-orange-200 rounded-lg p-3">
            <div className="text-sm text-orange-800">
              <strong>Modo Simulación:</strong> Esta operación no modificará datos reales. 
              Solo validará la conexión y mostrará estadísticas.
            </div>
          </div>
        )}

        {/* Results */}
        {importResult && (
          <div className="space-y-3">
            <div className="flex items-center justify-between">
              <span className="text-sm font-medium">Resultado:</span>
              <Badge variant={importResult.success ? "default" : "destructive"}>
                {importResult.success ? "Exitoso" : "Error"}
              </Badge>
            </div>

            {importResult.success && importResult.metrics && (
              <div className="space-y-2">
                <div className="text-sm font-medium">Métricas:</div>
                <div className="grid grid-cols-2 gap-4 text-sm">
                  <div>
                    <span className="text-muted-foreground">Total procesadas:</span>
                    <div className="font-medium">{importResult.metrics.total_processed}</div>
                  </div>
                  <div>
                    <span className="text-muted-foreground">Total obtenidas:</span>
                    <div className="font-medium">{importResult.metrics.total_fetched}</div>
                  </div>
                  
                  {!dryRun && (
                    <>
                      <div>
                        <span className="text-muted-foreground">Nuevas:</span>
                        <div className="font-medium text-green-600">{importResult.metrics.new_properties}</div>
                      </div>
                      <div>
                        <span className="text-muted-foreground">Actualizadas:</span>
                        <div className="font-medium text-blue-600">{importResult.metrics.updated_properties}</div>
                      </div>
                      <div>
                        <span className="text-muted-foreground">Sin cambios:</span>
                        <div className="font-medium text-gray-600">{importResult.metrics.unchanged_properties}</div>
                      </div>
                      <div>
                        <span className="text-muted-foreground">Desactivadas:</span>
                        <div className="font-medium text-orange-600">{importResult.metrics.deactivated_properties || 0}</div>
                      </div>
                      <div>
                        <span className="text-muted-foreground">Errores:</span>
                        <div className="font-medium text-red-600">{importResult.metrics.errors_count || 0}</div>
                      </div>
                    </>
                  )}
                </div>

                <div className="text-xs text-muted-foreground">
                  Run ID: {importResult.run_id}
                </div>
              </div>
            )}

            {importResult.error && (
              <div className="bg-destructive/10 text-destructive p-3 rounded text-sm">
                <strong>Error:</strong> {importResult.error}
              </div>
            )}
          </div>
        )}

        <div className="text-xs text-muted-foreground">
          <Settings className="inline h-3 w-3 mr-1" />
          Configuración: {batchSize} propiedades por lote, {concurrency} lotes paralelos
          {dryRun && " • Modo simulación activado"}
        </div>
      </CardContent>
    </Card>
  );
};