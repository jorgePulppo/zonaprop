import { useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Loader2, Lock, Activity } from "lucide-react";
import { syncLockService } from "@/lib/supabase-zp";
import { useToast } from "@/hooks/use-toast";

export const TestSyncFunctions = () => {
  const [isTestingLock, setIsTestingLock] = useState(false);
  const [testResult, setTestResult] = useState<string>("");
  const { toast } = useToast();

  const testLockFunctions = async () => {
    setIsTestingLock(true);
    setTestResult("");
    
    try {
      // Test básico del sistema de locks
      const status = await syncLockService.getLockStatus();
      
      if (status.success) {
        setTestResult("Lock system funcionando correctamente");
        toast({
          title: "Test exitoso",
          description: "El sistema de locks está operativo",
        });
      } else {
        setTestResult("Error en el sistema de locks");
        toast({
          title: "Test fallido",
          description: "El sistema de locks no responde",
          variant: "destructive"
        });
      }
    } catch (error) {
      console.error('Test failed:', error);
      setTestResult(`Error: ${error instanceof Error ? error.message : "Desconocido"}`);
      toast({
        title: "Error en test",
        description: "No se pudo conectar con el sistema de locks",
        variant: "destructive"
      });
    } finally {
      setIsTestingLock(false);
    }
  };

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center gap-2">
          <Activity className="h-5 w-5" />
          Test Sistema de Locks
        </CardTitle>
      </CardHeader>
      <CardContent className="space-y-4">
        <Button 
          onClick={testLockFunctions} 
          disabled={isTestingLock}
          className="w-full"
        >
          {isTestingLock ? (
            <>
              <Loader2 className="mr-2 h-4 w-4 animate-spin" />
              Probando...
            </>
          ) : (
            <>
              <Lock className="mr-2 h-4 w-4" />
              Probar Locks
            </>
          )}
        </Button>

        {testResult && (
          <div className="mt-4">
            <Badge 
              variant={testResult.includes("Error") ? "destructive" : "default"} 
              className="w-full justify-center py-2"
            >
              {testResult}
            </Badge>
          </div>
        )}
      </CardContent>
    </Card>
  );
};