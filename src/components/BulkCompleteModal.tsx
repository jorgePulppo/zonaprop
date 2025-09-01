import { useState } from "react";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { AlertTriangle, CheckCircle2 } from "lucide-react";
import { Badge } from "@/components/ui/badge";

interface Task {
  id: string;
  type: 'PUBLISH' | 'UNPUBLISH' | 'UPDATE';
  status: 'PENDING' | 'IN_PROGRESS' | 'DONE';
  property_title?: string;
  property_address?: string;
}

interface BulkCompleteModalProps {
  isOpen: boolean;
  onClose: () => void;
  onConfirm: () => Promise<void>;
  agencyName: string;
  tasks: Task[];
  isLoading?: boolean;
}

export const BulkCompleteModal = ({ 
  isOpen, 
  onClose, 
  onConfirm, 
  agencyName, 
  tasks,
  isLoading = false 
}: BulkCompleteModalProps) => {
  const [confirming, setConfirming] = useState(false);

  const handleConfirm = async () => {
    setConfirming(true);
    try {
      await onConfirm();
      onClose();
    } catch (error) {
      console.error('Error completing tasks:', error);
    } finally {
      setConfirming(false);
    }
  };

  const incompleteTasks = tasks.filter(task => task.status !== 'DONE');
  const tasksByType = incompleteTasks.reduce((acc, task) => {
    acc[task.type] = (acc[task.type] || 0) + 1;
    return acc;
  }, {} as Record<string, number>);

  return (
    <Dialog open={isOpen} onOpenChange={onClose}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-full bg-destructive/10">
              <AlertTriangle className="h-5 w-5 text-destructive" />
            </div>
            <div>
              <DialogTitle>Completar todas las tareas</DialogTitle>
              <DialogDescription className="text-sm text-muted-foreground">
                {agencyName}
              </DialogDescription>
            </div>
          </div>
        </DialogHeader>

        <div className="py-4">
          <div className="space-y-3">
            <p className="text-sm text-muted-foreground">
              Se completarán <span className="font-medium text-foreground">{incompleteTasks.length} tareas</span> de esta inmobiliaria:
            </p>
            
            <div className="flex flex-wrap gap-2">
              {Object.entries(tasksByType).map(([type, count]) => {
                const typeConfig = {
                  PUBLISH: { label: 'Publicar', variant: 'default' as const },
                  UNPUBLISH: { label: 'Despublicar', variant: 'secondary' as const },
                  UPDATE: { label: 'Actualizar', variant: 'outline' as const }
                };
                
                return (
                  <Badge key={type} variant={typeConfig[type as keyof typeof typeConfig]?.variant}>
                    {count} {typeConfig[type as keyof typeof typeConfig]?.label}
                  </Badge>
                );
              })}
            </div>

            <div className="rounded-md bg-muted/50 p-3 text-xs text-muted-foreground">
              <div className="flex items-center gap-2 mb-1">
                <AlertTriangle className="h-3 w-3" />
                <span className="font-medium">Importante</span>
              </div>
              Esta acción marcará todas las tareas como completadas. Asegúrate de que todas las tareas han sido procesadas correctamente antes de continuar.
            </div>
          </div>
        </div>

        <DialogFooter>
          <Button variant="outline" onClick={onClose} disabled={confirming || isLoading}>
            Cancelar
          </Button>
          <Button 
            onClick={handleConfirm} 
            disabled={confirming || isLoading || incompleteTasks.length === 0}
            className="min-w-24"
          >
            {confirming ? (
              <div className="flex items-center gap-2">
                <div className="h-4 w-4 animate-spin rounded-full border-2 border-current border-t-transparent" />
                Completando...
              </div>
            ) : (
              <div className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4" />
                Completar {incompleteTasks.length} tareas
              </div>
            )}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
};