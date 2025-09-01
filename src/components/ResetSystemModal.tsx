import { useState } from 'react';
import {
  AlertDialog,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from '@/components/ui/alert-dialog';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Alert, AlertDescription } from '@/components/ui/alert';
import { AlertTriangle, Loader2 } from 'lucide-react';

interface ResetSystemModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onConfirm: () => Promise<void>;
  isLoading: boolean;
}

export const ResetSystemModal = ({ open, onOpenChange, onConfirm, isLoading }: ResetSystemModalProps) => {
  const [confirmationText, setConfirmationText] = useState('');
  const [step, setStep] = useState<'warning' | 'confirmation'>('warning');
  
  const resetModal = () => {
    setStep('warning');
    setConfirmationText('');
  };

  const handleClose = () => {
    resetModal();
    onOpenChange(false);
  };

  const handleConfirmReset = async () => {
    if (confirmationText === 'RESETEAR SISTEMA') {
      try {
        await onConfirm();
        handleClose();
      } catch (error) {
        // Error handling is done in parent component
      }
    }
  };

  const isConfirmDisabled = confirmationText !== 'RESETEAR SISTEMA' || isLoading;

  return (
    <AlertDialog open={open} onOpenChange={handleClose}>
      <AlertDialogContent className="max-w-md">
        <AlertDialogHeader>
          <AlertDialogTitle className="flex items-center text-destructive">
            <AlertTriangle className="h-5 w-5 mr-2" />
            Reset Total del Sistema
          </AlertDialogTitle>
          <AlertDialogDescription>
            {step === 'warning' ? (
              <div className="space-y-4">
                <div className="text-foreground">
                  Esta acción eliminará <strong>TODOS</strong> los datos del sistema de forma permanente.
                </div>
                
                <Alert className="border-destructive bg-destructive/10">
                  <AlertTriangle className="h-4 w-4" />
                  <AlertDescription className="space-y-2">
                    <div className="font-semibold">Se eliminarán:</div>
                    <ul className="text-sm space-y-1 ml-4">
                      <li>• Todas las propiedades</li>
                      <li>• Todas las tareas</li>
                      <li>• Todos los medios (imágenes, videos)</li>
                      <li>• Historial de sincronización</li>
                      <li>• Datos de staging</li>
                    </ul>
                  </AlertDescription>
                </Alert>

                <div className="text-sm text-muted-foreground">
                  <strong>¿Estás completamente seguro?</strong> Esta acción no se puede deshacer.
                </div>
              </div>
            ) : (
              <div className="space-y-4">
                <div>Para confirmar el reset, escribe exactamente:</div>
                <div className="text-center font-mono font-bold text-destructive bg-destructive/10 p-2 rounded">
                  RESETEAR SISTEMA
                </div>
              </div>
            )}
          </AlertDialogDescription>
        </AlertDialogHeader>

        {step === 'confirmation' && (
          <div className="space-y-2">
            <Label htmlFor="confirmation">Confirmación</Label>
            <Input
              id="confirmation"
              value={confirmationText}
              onChange={(e) => setConfirmationText(e.target.value)}
              placeholder="Escribe: RESETEAR SISTEMA"
              className="font-mono"
            />
          </div>
        )}

        <AlertDialogFooter className="flex-col sm:flex-row gap-2">
          {step === 'warning' ? (
            <>
              <Button variant="outline" onClick={handleClose} className="w-full sm:w-auto">
                Cancelar
              </Button>
              <Button 
                variant="destructive" 
                onClick={() => setStep('confirmation')}
                className="w-full sm:w-auto"
              >
                Continuar con Reset
              </Button>
            </>
          ) : (
            <>
              <Button 
                variant="outline" 
                onClick={() => setStep('warning')}
                disabled={isLoading}
                className="w-full sm:w-auto"
              >
                Volver
              </Button>
              <Button
                variant="destructive"
                onClick={handleConfirmReset}
                disabled={isConfirmDisabled}
                className="w-full sm:w-auto"
              >
                {isLoading ? (
                  <>
                    <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                    Reseteando...
                  </>
                ) : (
                  'Resetear Sistema'
                )}
              </Button>
            </>
          )}
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  );
};