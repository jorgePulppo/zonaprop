import { useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Loader2, Bug, Unlock, AlertTriangle } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";
import { useToast } from "@/hooks/use-toast";

export const DebugCard = () => {
  const [isLoading, setIsLoading] = useState(false);
  const [result, setResult] = useState<string | null>(null);
  const { toast } = useToast();

  const testDebug = async () => {
    setIsLoading(true);
    try {
      const { data, error } = await supabase.functions.invoke('pulppo-debug');
      if (error) throw error;
      
      const info = data.debug_info;
      const status = [
        `BD: ${info?.database_connection ? '✅' : '❌'}`,
        `Staging: ${info?.staging_table ? '✅' : '❌'}`, 
        `Pulppo: ${info?.pulppo_reachable ? '✅' : '❌'}`
      ].join(' | ');
      
      const lockInfo = info?.lock_status ? 
        ` | Lock: ${info.lock_status.locked_by || 'Activo'}` : 
        ' | Lock: Libre';
        
      setResult(`${status}${lockInfo}`);
      toast({ title: "Debug completado", variant: data.success ? "default" : "destructive" });
    } catch (error) {
      const msg = error instanceof Error ? error.message : "Error";
      setResult(`Error: ${msg}`);
      toast({ title: "Error", description: msg, variant: "destructive" });
    } finally {
      setIsLoading(false);
    }
  };

  const testRelease = async () => {
    setIsLoading(true);
    try {
      const { data, error } = await supabase.functions.invoke('sync-lock', { 
        body: { action: 'release' } 
      });
      if (error) throw error;
      setResult("Lock liberado ✅");
      toast({ title: "Lock liberado", variant: "default" });
    } catch (error) {
      const msg = error instanceof Error ? error.message : "Error";
      setResult(`Error liberando: ${msg}`);
      toast({ title: "Error", description: msg, variant: "destructive" });
    } finally {
      setIsLoading(false);
    }
  };

  const forceRelease = async () => {
    setIsLoading(true);
    try {
      const { data, error } = await supabase.functions.invoke('sync-lock', { 
        body: { action: 'acquire', force: true } 
      });
      if (error) throw error;
      
      // Immediately release it
      await supabase.functions.invoke('sync-lock', { 
        body: { action: 'release' } 
      });
      
      setResult("Lock forzado y liberado ✅");
      toast({ title: "Lock forzado y liberado", variant: "default" });
    } catch (error) {
      const msg = error instanceof Error ? error.message : "Error";
      setResult(`Error forzando: ${msg}`);
      toast({ title: "Error", description: msg, variant: "destructive" });
    } finally {
      setIsLoading(false);
    }
  };

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center gap-2">
          <Bug className="h-5 w-5" />
          Debug Sistema
        </CardTitle>
      </CardHeader>
      <CardContent className="space-y-4">
        <div className="flex gap-2">
          <Button onClick={testDebug} disabled={isLoading} variant="outline" className="flex-1">
            {isLoading ? <Loader2 className="mr-2 h-4 w-4 animate-spin" /> : <Bug className="mr-2 h-4 w-4" />}
            Debug
          </Button>
          <Button onClick={testRelease} disabled={isLoading} variant="outline">
            <Unlock className="h-4 w-4" />
          </Button>
          <Button onClick={forceRelease} disabled={isLoading} variant="destructive" size="sm">
            <AlertTriangle className="h-4 w-4" />
          </Button>
        </div>
        
        {result && (
          <div className="text-sm p-3 bg-muted rounded font-mono">
            {result}
          </div>
        )}
      </CardContent>
    </Card>
  );
};