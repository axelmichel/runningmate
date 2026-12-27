import { useMutation, useQueryClient } from "@tanstack/react-query";
import { RotateCcw, Trash2, Upload } from "lucide-react";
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
import { DropdownMenuItem, DropdownMenuSeparator } from "@/components/ui/dropdown-menu";
import { invalidateGoals } from "@/features/goals/goal-math";
import { invalidateSegments } from "@/features/segments/segment-math";
import { invalidateTraining } from "@/features/training/training-math";
import { t } from "@/i18n";
import { api } from "@/lib/api";

/** What the menu of an activity does, in the list and in the activity itself. */
function useActivityActions(onDeleted?: (id: number) => void) {
  const queryClient = useQueryClient();
  const changed = () => {
    void queryClient.invalidateQueries({ queryKey: ["activities"] });
    invalidateSegments(queryClient);
    invalidateGoals(queryClient);
    invalidateTraining(queryClient);
  };

  const remove = useMutation({
    mutationFn: (id: number) => api.deleteActivity(id),
    onSuccess: (_, id) => {
      toast.success(t("Activity deleted"));
      onDeleted?.(id);
      changed();
      // Its photos and videos are gone too.
      void queryClient.invalidateQueries({ queryKey: ["gallery"] });
      void queryClient.invalidateQueries({ queryKey: ["recentPhotos"] });
    },
    onError: (error) =>
      toast.error(t("Could not delete the activity: {{error}}", { error: String(error) })),
  });

  const reimport = useMutation({
    mutationFn: (id: number) => api.reimportActivity(id),
    onSuccess: (_, id) => {
      toast.success(t("Activity recomputed from its TCX file"));
      changed();
      void queryClient.invalidateQueries({ queryKey: ["activity", id] });
      void queryClient.invalidateQueries({ queryKey: ["bestPerformances", id] });
    },
    onError: (error) => toast.error(t("Could not re-import: {{error}}", { error: String(error) })),
  });

  const uploadGarmin = useMutation({
    mutationFn: (id: number) => api.garminUpload([id]),
    onSuccess: (summary, id) => {
      if (summary.imported > 0) toast.success(t("Uploaded to Garmin Connect"));
      else if (summary.duplicates > 0) toast.info(t("Garmin Connect already has this activity"));
      else toast.error(t("The upload to Garmin Connect failed"));
      void queryClient.invalidateQueries({ queryKey: ["links", id] });
    },
    onError: (error) =>
      toast.error(
        String(error).includes("garmin-sign-in-required")
          ? t("Sign in to Garmin Connect under Connections first.")
          : t("The upload to Garmin Connect failed"),
      ),
  });

  return { remove, reimport, uploadGarmin };
}

/** Entries of the menu of an activity; deleting asks first, in a [`DeleteActivityDialog`]. */
export function ActivityMenuItems({ id, onDelete }: { id: number; onDelete: () => void }) {
  const { reimport, uploadGarmin } = useActivityActions();
  return (
    <>
      <DropdownMenuItem onSelect={() => reimport.mutate(id)}>
        <RotateCcw />
        {t("Re-import from TCX")}
      </DropdownMenuItem>
      <DropdownMenuItem onSelect={() => uploadGarmin.mutate(id)}>
        <Upload />
        {t("Upload to Garmin Connect")}
      </DropdownMenuItem>
      <DropdownMenuSeparator />
      <DropdownMenuItem variant="destructive" onSelect={onDelete}>
        <Trash2 />
        {t("Delete…")}
      </DropdownMenuItem>
    </>
  );
}

/** Asks before it deletes the activity. */
export function DeleteActivityDialog({
  activity,
  onClose,
  onDeleted,
}: {
  /** `null` while nothing is to be deleted. */
  activity: { id: number; title: string | null } | null;
  onClose: () => void;
  onDeleted: (id: number) => void;
}) {
  const { remove } = useActivityActions(onDeleted);
  return (
    <AlertDialog open={activity !== null} onOpenChange={(open) => !open && onClose()}>
      <AlertDialogContent>
        <AlertDialogHeader>
          <AlertDialogTitle>{t("Delete activity?")}</AlertDialogTitle>
          <AlertDialogDescription>
            {t(
              "“{{title}}” is removed with everything that belongs to it: its file, splits, weather, best performances, segment passes and summary, and the photos and videos copied into RunningMate. Linked originals stay where they are. This can't be undone.",
              { title: activity?.title },
            )}
          </AlertDialogDescription>
        </AlertDialogHeader>
        <AlertDialogFooter>
          <AlertDialogCancel>{t("Cancel")}</AlertDialogCancel>
          <AlertDialogAction
            variant="destructive"
            onClick={() => activity && remove.mutate(activity.id)}
          >
            {t("Delete")}
          </AlertDialogAction>
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  );
}
