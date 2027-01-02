import { useIsMutating, useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { listen } from "@tauri-apps/api/event";
import { useState } from "react";
import { toast } from "sonner";

import type { PhotoSize } from "@/bindings/PhotoSize";
import type { ShrinkProgress } from "@/bindings/ShrinkProgress";
import { DIALOG_BUTTON } from "@/components/dialog-frame";
import { RadioRows } from "@/components/form-parts";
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
import { Progress } from "@/components/ui/progress";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { formatBytes } from "./validation";

/** The presets with what they are good for; sizes measured on 12-megapixel phone photos. */
const PHOTO_SIZES: { value: PhotoSize; label: string; detail: string }[] = [
  {
    value: "recommended",
    label: tk("Recommended"),
    detail: tk("2560 px, quality 85, sharp on a Retina laptop · about 0.7 to 2.5 MB per photo"),
  },
  {
    value: "large",
    label: tk("Large"),
    detail: tk("3840 px, quality 90, for 4K and 5K displays · about 2 to 5.5 MB"),
  },
  {
    value: "small",
    label: tk("Small"),
    detail: tk("1920 px, quality 80, takes the least space · about 0.4 to 1.3 MB"),
  },
  { value: "original", label: tk("Original"), detail: tk("unchanged · about 2 to 8 MB") },
];

/** How far photos copied into RunningMate are scaled down (`photo_size` in settings.json). */
export function PhotoSizeSetting({
  value,
  onChange,
}: {
  value: PhotoSize;
  onChange: (size: PhotoSize) => void;
}) {
  return (
    <Card className="gap-1 rounded-[18px] px-4 pt-3.5 pb-0">
      <h3 className="text-[15px] leading-5 font-semibold">{t("Photo size")}</h3>
      <p className="text-[13px] leading-[18px] text-muted-foreground">
        {t("Photos copied into RunningMate are scaled down to this size and saved as JPEG.")}
      </p>
      <RadioRows
        label={t("Photo size")}
        options={PHOTO_SIZES.map(({ value, label, detail }) => ({
          value,
          label: t(label),
          detail: t(detail),
        }))}
        value={value}
        onChange={onChange}
      />
    </Card>
  );
}

/** Replaces stored copies larger than the photo size by smaller ones, with progress. */
export function ShrinkPhotos({ size }: { size: PhotoSize }) {
  const queryClient = useQueryClient();
  const [confirming, setConfirming] = useState(false);
  const [progress, setProgress] = useState<ShrinkProgress | null>(null);
  const preview = useQuery({
    queryKey: ["photosToShrink", size],
    queryFn: api.photosToShrink,
    enabled: size !== "original",
  });
  const shrink = useMutation({
    mutationKey: ["shrinkPhotos"],
    mutationFn: async () => {
      setProgress(null);
      const stop = await listen<ShrinkProgress>("media://shrink", (event) =>
        setProgress(event.payload),
      );
      try {
        return await api.shrinkPhotos();
      } finally {
        stop();
      }
    },
    onSuccess: (summary) => {
      toast.success(
        t("{{count}} photos shrunk, {{size}} saved", {
          count: summary.shrunk,
          photos: formatNumber(summary.shrunk),
          size: formatBytes(summary.saved),
        }),
      );
      if (summary.failed > 0) {
        toast.error(
          t("{{count}} photos couldn't be shrunk and were left as they are", {
            count: summary.failed,
            photos: formatNumber(summary.failed),
          }),
        );
      }
    },
    onError: (error) =>
      toast.error(t("Could not shrink the photos: {{error}}", { error: String(error) })),
    onSettled: () => {
      setProgress(null);
      for (const key of ["storage", "photosToShrink", "gallery", "recentPhotos", "media"]) {
        void queryClient.invalidateQueries({ queryKey: [key] });
      }
    },
  });
  // Also true when the run was started before the settings were closed and opened again.
  const running = useIsMutating({ mutationKey: ["shrinkPhotos"] }) > 0;

  if (size === "original") return null;
  const count = preview.data?.photos ?? 0;

  return (
    <Card className="flex-row items-center gap-4 rounded-[18px] px-4 py-3.5">
      <div className="grid min-w-0 flex-1 gap-0.5">
        <h3 className="text-base leading-[21px] font-medium">{t("Shrink stored photos")}</h3>
        {running ? (
          <div className="grid gap-1.5 pt-1">
            <Progress value={progress ? (progress.done / progress.total) * 100 : 0} />
            <p className="text-[13px] leading-[18px] text-muted-foreground">
              {progress
                ? t("{{done}} of {{total}} photos · {{size}} saved", {
                    done: formatNumber(progress.done),
                    total: formatNumber(progress.total),
                    size: formatBytes(progress.saved),
                  })
                : t("Shrinking photos…")}
            </p>
          </div>
        ) : preview.data ? (
          <p className="text-[13px] leading-[18px] text-muted-foreground">
            {count === 0
              ? t("All stored photos fit this size.")
              : t("{{count}} stored photos are larger than this size ({{size}} together).", {
                  count,
                  photos: formatNumber(count),
                  size: formatBytes(preview.data.bytes),
                })}
          </p>
        ) : null}
      </div>
      <Button
        variant="outline"
        className={DIALOG_BUTTON}
        disabled={running || count === 0}
        onClick={() => setConfirming(true)}
      >
        {t("Shrink…")}
      </Button>
      <AlertDialog open={confirming} onOpenChange={setConfirming}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t("Shrink stored photos?")}</AlertDialogTitle>
            <AlertDialogDescription>
              {t(
                "{{count}} photos copied into RunningMate are replaced by smaller versions at the chosen size. Linked photos and their originals stay untouched. This can't be undone.",
                { count, photos: formatNumber(count) },
              )}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>{t("Cancel")}</AlertDialogCancel>
            <AlertDialogAction onClick={() => shrink.mutate()}>
              {t("Shrink photos")}
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </Card>
  );
}
