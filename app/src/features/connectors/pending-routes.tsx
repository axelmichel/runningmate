import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Trash2 } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import type { FixEdit } from "@/bindings/FixEdit";
import type { PendingRoute } from "@/bindings/PendingRoute";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Skeleton } from "@/components/ui/skeleton";
import { SportTile } from "@/features/activities/sport-tile";
import { SectionHead } from "@/features/calendar/section";
import { RouteFixEditor } from "@/features/detail/route-fix-editor";
import { invalidateGoals } from "@/features/goals/goal-math";
import { invalidateSegments } from "@/features/segments/segment-math";
import { invalidateTraining } from "@/features/training/training-math";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDateTime, formatDuration, formatNumber } from "@/lib/format";

/** Under `activities`, so every import run refreshes it. */
const PENDING_KEY = ["activities", "pendingRoutes"];

/** Draws the whole route of a file without GPS, then imports it. */
export function DrawRouteDialog({
  file,
  onClose,
}: {
  file: PendingRoute | null;
  onClose: () => void;
}) {
  const queryClient = useQueryClient();
  const { data: source } = useQuery({
    queryKey: ["pendingFixSource", file?.fileId],
    queryFn: () => api.pendingFixSource(file!.fileId),
    enabled: file !== null,
  });
  const save = useMutation({
    mutationFn: (edits: FixEdit[]) => api.applyPendingFix(file!.fileId, edits),
    onSuccess: (outcome) => {
      void queryClient.invalidateQueries({ queryKey: ["activities"] });
      invalidateSegments(queryClient);
      invalidateGoals(queryClient);
      invalidateTraining(queryClient);
      if (outcome.status === "similar") {
        toast.info(t("Already there (same day and distance)"));
        return;
      }
      if (outcome.status === "deleted") {
        // The file is gone from the list, so there is nothing left to draw.
        toast.info(t("Deleted before, not imported again"));
        onClose();
        return;
      }
      toast.success(
        outcome.status === "duplicate" ? t("Already imported") : t("Activity imported"),
      );
      onClose();
    },
    onError: (e) => toast.error(t("Could not save: {{error}}", { error: String(e) })),
  });

  return (
    <Dialog open={file !== null} onOpenChange={(open) => !open && !save.isPending && onClose()}>
      <DialogContent className="flex h-[85vh] max-w-6xl flex-col gap-4 sm:max-w-6xl">
        <DialogHeader>
          <DialogTitle>{t("Draw the route")}</DialogTitle>
          <DialogDescription>
            {t("This file has no GPS. Click the route you ran on the map, from start to finish.")}
          </DialogDescription>
        </DialogHeader>
        <div className="scrollbar-visible min-h-0 flex-1 overflow-y-auto">
          {source ? (
            <RouteFixEditor
              source={source}
              saving={save.isPending}
              // Waited for when the page is left with a route that isn't saved.
              onSave={(edits) => save.mutateAsync(edits)}
            />
          ) : (
            <Skeleton className="size-full" />
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}

/** Imported files without GPS, which become activities once their route is drawn. */
export function PendingRoutes() {
  const queryClient = useQueryClient();
  const [drawing, setDrawing] = useState<PendingRoute | null>(null);
  const { data: files = [] } = useQuery({ queryKey: PENDING_KEY, queryFn: api.pendingRoutes });
  const discard = useMutation({
    mutationFn: (fileId: string) => api.discardPendingRoute(fileId),
    onSuccess: () => void queryClient.invalidateQueries({ queryKey: PENDING_KEY }),
    onError: (e) => toast.error(String(e)),
  });
  if (files.length === 0) return null;

  return (
    <>
      <div className="mt-2">
        <SectionHead title={t("Waiting for a route")} />
      </div>
      {files.map((file) => (
        <Card
          key={file.fileId}
          className="flex-row items-center gap-3 rounded-[18px] px-3.5 py-3"
          title={file.fileId}
        >
          <SportTile view={file.viewMode} />
          <span className="grid min-w-0 flex-1">
            <span className="text-[15px] leading-5 font-semibold">
              {t(file.sport)}
              {file.distance != null && `, ${formatNumber(file.distance, 1)} km`}
            </span>
            <span className="text-[13px] leading-[18px] text-muted-foreground tabular-nums">
              {formatDateTime(file.start)} · {formatDuration(file.duration)}
            </span>
            <span data-private className="truncate text-xs text-muted-foreground">
              {file.fileId}
            </span>
          </span>
          <Button
            size="xl"
            variant="outline"
            className="px-3.5 text-sm"
            onClick={() => setDrawing(file)}
          >
            {t("Draw")}
          </Button>
          <Button
            size="icon"
            variant="ghost"
            className="-mx-1.5"
            aria-label={t("Remove")}
            title={t("Remove")}
            disabled={discard.isPending}
            onClick={() => discard.mutate(file.fileId)}
          >
            <Trash2 />
          </Button>
        </Card>
      ))}
      <p className="text-[13px] leading-[19px] text-muted-foreground">
        {t("These files have no GPS. Draw the route to import them.")}
      </p>
      <DrawRouteDialog file={drawing} onClose={() => setDrawing(null)} />
    </>
  );
}
