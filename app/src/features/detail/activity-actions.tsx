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
import { Card } from "@/components/ui/card";
import { DropdownMenuItem, DropdownMenuSeparator } from "@/components/ui/dropdown-menu";
import { invalidateGoals } from "@/features/goals/goal-math";
import { invalidateSegments } from "@/features/segments/segment-math";
import { invalidateTraining } from "@/features/training/training-math";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { cn } from "@/lib/utils";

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

/** What can be done with an activity as a whole; deleting asks first, in the page's dialog. */
function useActions(id: number, onDelete: () => void) {
  const { reimport, uploadGarmin } = useActivityActions();
  return {
    changes: [
      {
        label: t("Re-import from TCX"),
        icon: RotateCcw,
        isBusy: reimport.isPending,
        onSelect: () => reimport.mutate(id),
      },
      {
        label: t("Upload to Garmin Connect"),
        icon: Upload,
        isBusy: uploadGarmin.isPending,
        onSelect: () => uploadGarmin.mutate(id),
      },
    ],
    remove: { label: t("Delete…"), icon: Trash2, onSelect: onDelete },
  };
}

type ActionsProps = {
  id: number;
  /** Opens a [`DeleteActivityDialog`]. */
  onDelete: () => void;
};

/** Entries of the menu of an activity. */
export function ActivityMenuItems({ id, onDelete }: ActionsProps) {
  const { changes, remove } = useActions(id, onDelete);
  return (
    <>
      {changes.map(({ label, icon: Icon, onSelect }) => (
        <DropdownMenuItem key={label} onSelect={onSelect}>
          <Icon />
          {label}
        </DropdownMenuItem>
      ))}
      <DropdownMenuSeparator />
      <DropdownMenuItem variant="destructive" onSelect={remove.onSelect}>
        <remove.icon />
        {remove.label}
      </DropdownMenuItem>
    </>
  );
}

/** The same as the menu, on the page. */
export function ActivityActionsCard({ id, onDelete }: ActionsProps) {
  const { changes, remove } = useActions(id, onDelete);
  const row =
    "flex min-h-14 w-full items-center gap-3 text-left text-[15px] font-medium outline-none not-last:border-b hover:text-primary focus-visible:ring-3 focus-visible:ring-ring/50 disabled:opacity-50 [&_svg]:size-4";
  return (
    <Card className="gap-0 rounded-[18px] px-4 py-0">
      {changes.map(({ label, icon: Icon, isBusy, onSelect }) => (
        <button key={label} type="button" className={row} disabled={isBusy} onClick={onSelect}>
          <Icon />
          {label}
        </button>
      ))}
      <button type="button" className={cn(row, "text-destructive")} onClick={remove.onSelect}>
        <remove.icon />
        {remove.label}
      </button>
    </Card>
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
