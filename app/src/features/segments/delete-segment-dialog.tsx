import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";

import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/components/ui/alert-dialog";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { invalidateSegments } from "./segment-math";

/** Asks before a segment is deleted. */
export function DeleteSegmentDialog({
  segmentId,
  open,
  onOpenChange,
  onDeleted,
}: {
  segmentId: number;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onDeleted?: () => void;
}) {
  const queryClient = useQueryClient();
  const remove = useMutation({
    mutationFn: () => api.deleteSegment(segmentId),
    onSuccess: () => {
      toast.success(t("Segment deleted"));
      onDeleted?.();
      invalidateSegments(queryClient);
    },
    onError: (error) =>
      toast.error(t("Could not delete the segment: {{error}}", { error: String(error) })),
  });
  return (
    <AlertDialog open={open} onOpenChange={onOpenChange}>
      <AlertDialogContent>
        <AlertDialogHeader>
          <AlertDialogTitle>{t("Delete this segment?")}</AlertDialogTitle>
          <AlertDialogDescription>
            {t("The segment and its ranking are removed; the activities stay as they are.")}
          </AlertDialogDescription>
        </AlertDialogHeader>
        <AlertDialogFooter>
          <AlertDialogCancel>{t("Cancel")}</AlertDialogCancel>
          <AlertDialogAction variant="destructive" onClick={() => remove.mutate()}>
            {t("Delete")}
          </AlertDialogAction>
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  );
}
