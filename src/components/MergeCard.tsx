import { useState } from "react";
import { Card, CardContent, CardDescription, CardFooter, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Switch } from "@/components/ui/switch";
import { Label } from "@/components/ui/label";
import { Separator } from "@/components/ui/separator";
import { ArrowRight, Database, AlertCircle, CheckCircle2 } from "lucide-react";
import { pulppoService } from "@/lib/supabase-zp";
import { toast } from "sonner";

export const MergeCard = () => {
  const [isMerging, setIsMerging] = useState(false);
  const [mergeResult, setMergeResult] = useState<any>(null);
  const [force, setForce] = useState(false);
  const [selectedRunId, setSelectedRunId] = useState("");

  const runMerge = async () => {
    if (!selectedRunId.trim()) {
      toast.error("Please enter a run ID");
      return;
    }

    setIsMerging(true);
    setMergeResult(null);

    try {
      const result = await pulppoService.mergeToFinal(selectedRunId.trim(), force);
      
      setMergeResult(result);
      
      if (result.success) {
        toast.success(`Merge completed successfully! ${result.merge_results.total_processed} properties processed`);
      } else {
        toast.error("Merge failed: " + result.message);
      }
    } catch (error: any) {
      console.error('Merge error:', error);
      toast.error("Merge failed: " + error.message);
      setMergeResult({ success: false, error: error.message });
    } finally {
      setIsMerging(false);
    }
  };

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center gap-2">
          <ArrowRight className="h-5 w-5" />
          Merge Staging to Final
        </CardTitle>
        <CardDescription>
          Process staging data and move to final tables with media
        </CardDescription>
      </CardHeader>
      
      <CardContent className="space-y-4">
        <div className="space-y-2">
          <Label htmlFor="runId">Run ID</Label>
          <input
            id="runId"
            type="text"
            value={selectedRunId}
            onChange={(e) => setSelectedRunId(e.target.value)}
            placeholder="Enter run ID to merge"
            className="w-full p-2 border rounded-md"
          />
        </div>

        <div className="flex items-center space-x-2">
          <Switch
            id="force-merge"
            checked={force}
            onCheckedChange={setForce}
          />
          <Label htmlFor="force-merge">Force merge (bypass locks)</Label>
        </div>

        <Button 
          onClick={runMerge} 
          disabled={isMerging || !selectedRunId.trim()}
          className="w-full"
        >
          {isMerging ? (
            <>
              <Database className="mr-2 h-4 w-4 animate-spin" />
              Merging staging data...
            </>
          ) : (
            <>
              <ArrowRight className="mr-2 h-4 w-4" />
              Merge to Final Tables
            </>
          )}
        </Button>

        {mergeResult && (
          <div className="space-y-3">
            <Separator />
            
            {mergeResult.success ? (
              <Alert>
                <CheckCircle2 className="h-4 w-4" />
                <AlertDescription>
                  <strong>Merge completed successfully!</strong>
                </AlertDescription>
              </Alert>
            ) : (
              <Alert variant="destructive">
                <AlertCircle className="h-4 w-4" />
                <AlertDescription>
                  <strong>Merge failed:</strong> {mergeResult.error || "Unknown error"}
                </AlertDescription>
              </Alert>
            )}

            {mergeResult.success && mergeResult.merge_results && (
              <div className="space-y-3">
                <div className="text-sm font-medium">Merge Results:</div>
                <div className="grid grid-cols-2 gap-3 text-sm">
                  <div className="space-y-1">
                    <Badge variant="secondary">New: {mergeResult.merge_results.new_properties}</Badge>
                    <Badge variant="outline">Updated: {mergeResult.merge_results.updated_properties}</Badge>
                  </div>
                  <div className="space-y-1">
                    <Badge variant="secondary">Unchanged: {mergeResult.merge_results.unchanged_properties}</Badge>
                    <Badge variant="outline">Media: {mergeResult.merge_results.new_media}</Badge>
                  </div>
                  <div className="col-span-2">
                    <Badge variant="default">Total Processed: {mergeResult.merge_results.total_processed}</Badge>
                  </div>
                </div>

                {mergeResult.task_results && !mergeResult.task_results.error && (
                  <>
                    <div className="text-sm font-medium mt-4">Tasks Generated:</div>
                    <div className="grid grid-cols-2 gap-3 text-sm">
                      <div className="space-y-1">
                        <Badge variant="secondary">Created: {mergeResult.task_results.tasks_created || 0}</Badge>
                        <Badge variant="outline">Merged: {mergeResult.task_results.tasks_merged || 0}</Badge>
                      </div>
                      <div className="space-y-1">
                        <Badge variant="default">Publish: {mergeResult.task_results.breakdown?.publish || 0}</Badge>
                        <Badge variant="destructive">Unpublish: {mergeResult.task_results.breakdown?.unpublish || 0}</Badge>
                      </div>
                      <div className="col-span-2">
                        <Badge variant="secondary">Update: {mergeResult.task_results.breakdown?.update || 0}</Badge>
                      </div>
                    </div>
                  </>
                )}

                {mergeResult.task_results?.error && (
                  <Alert variant="destructive">
                    <AlertCircle className="h-4 w-4" />
                    <AlertDescription>
                      <strong>Task generation failed:</strong> {mergeResult.task_results.details || "Unknown error"}
                    </AlertDescription>
                  </Alert>
                )}
              </div>
            )}

            {mergeResult.run_id && (
              <div className="text-xs text-muted-foreground">
                <strong>Run ID:</strong> {mergeResult.run_id}
              </div>
            )}
          </div>
        )}
      </CardContent>

      <CardFooter className="text-xs text-muted-foreground">
        Configuration: Force = {force ? "enabled" : "disabled"}
      </CardFooter>
    </Card>
  );
};