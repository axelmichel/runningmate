import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import { DIALOG_BUTTON } from "@/components/dialog-frame";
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
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { dailyValuesStored } from "./daily-values-text";

/** The daily values the iPhone sent, and the way to delete them. */
export function DailyValues() {
  const queryClient = useQueryClient();
  const [confirming, setConfirming] = useState(false);
  const { data: info } = useQuery({ queryKey: ["dailyValues"], queryFn: api.dailyValuesInfo });
  const remove = useMutation({
    mutationFn: api.deleteDailyValues,
    onSuccess: () => toast.success(t("Daily values deleted")),
    onError: (error) => toast.error(t("Could not delete: {{error}}", { error: String(error) })),
    onSettled: () => queryClient.invalidateQueries({ queryKey: ["dailyValues"] }),
  });
  if (!info) return null;

  return (
    <Card className="flex-row items-center gap-4 rounded-[18px] px-4 py-3.5">
      <div className="grid min-w-0 flex-1 gap-0.5">
        <h3 className="text-base leading-[21px] font-medium">
          {t("Daily values from the iPhone")}
        </h3>
        <p className="text-[13px] leading-[18px] text-muted-foreground">
          {dailyValuesStored(info)}
        </p>
        <p className="text-[13px] leading-[18px] text-muted-foreground">
          {t(
            "Steps, sleep, resting heart rate, HRV, weight and VO2max for each day. They are only used on this computer, and never given to the AI.",
          )}
        </p>
      </div>
      <Button
        variant="outline"
        className={DIALOG_BUTTON}
        disabled={info.days === 0 || remove.isPending}
        onClick={() => setConfirming(true)}
      >
        {t("Delete…")}
      </Button>
      <AlertDialog open={confirming} onOpenChange={setConfirming}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t("Delete the daily values?")}</AlertDialogTitle>
            <AlertDialogDescription>
              {t(
                "They are deleted on this computer and stay on the iPhone. While sending them is switched on there, new ones and those of the last days come again.",
              )}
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
    </Card>
  );
}
