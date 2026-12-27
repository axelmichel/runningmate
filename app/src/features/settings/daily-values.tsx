import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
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
import { Button } from "@/components/ui/button";
import { Label } from "@/components/ui/label";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDateTime, formatNumber } from "@/lib/format";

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
    <div className="grid gap-2">
      <Label>{t("Daily values from the iPhone")}</Label>
      <p className="text-sm text-muted-foreground">
        {info.days === 0
          ? t(
              "None stored. You can switch them on in RunningMate on the iPhone, under Connections.",
            )
          : t("{{count}} days, as of {{date}}", {
              count: info.days,
              days: formatNumber(info.days),
              date: formatDateTime(info.asOf),
            })}
      </p>
      <p className="text-xs text-muted-foreground">
        {t(
          "Steps, sleep, resting heart rate, HRV, weight and VO2max for each day. They are only used on this computer, and never given to the AI.",
        )}
      </p>
      <div>
        <Button
          variant="outline"
          size="sm"
          disabled={info.days === 0 || remove.isPending}
          onClick={() => setConfirming(true)}
        >
          {t("Delete daily values…")}
        </Button>
      </div>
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
    </div>
  );
}
