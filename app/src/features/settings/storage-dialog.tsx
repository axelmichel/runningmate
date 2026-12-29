import { useQuery } from "@tanstack/react-query";

import type { StorageInfo } from "@/bindings/StorageInfo";
import type { SystemSettings } from "@/bindings/SystemSettings";
import { DialogFrame } from "@/components/dialog-frame";
import { Card } from "@/components/ui/card";
import { DoneButton } from "@/features/connectors/range-dialog";
import { LoadError } from "@/features/daily-values/parts";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { DailyValues } from "./daily-values";
import { PhotoSizeSetting, ShrinkPhotos } from "./photo-size";
import type { SaveSettings } from "./use-settings";
import { formatBytes } from "./validation";

/** The parts of the data folder; they add up to its size. */
function parts(info: StorageInfo) {
  const files = (count: number) => t("{{count}} files", { count, files: formatNumber(count) });
  return [
    {
      name: t("Photos and videos"),
      detail: files(info.mediaFiles),
      size: info.mediaSize,
      color: "var(--primary)",
    },
    {
      name: t("Activity files"),
      detail: [
        files(info.activityFiles),
        ...(info.keptOriginals > 0
          ? [
              t("including {{count}} originals kept by fixes ({{size}})", {
                count: info.keptOriginals,
                size: formatBytes(info.keptOriginalsSize),
              }),
            ]
          : []),
      ].join(" · "),
      size: info.activitySize,
      color: "var(--sport-running)",
    },
    {
      name: t("Database and other"),
      size: Math.max(0, info.totalSize - info.mediaSize - info.activitySize),
      color: "var(--sport-walking)",
    },
  ];
}

function Usage({ info }: { info: StorageInfo }) {
  const used = parts(info);
  return (
    <Card className="gap-0 rounded-[18px] px-4 pt-4 pb-1.5">
      <div className="flex items-baseline justify-between gap-4">
        <span className="shrink-0 text-[22px] leading-7 font-semibold tracking-[-0.01em]">
          {formatBytes(info.totalSize)}
        </span>
        <span
          data-private
          className="min-w-0 text-right text-[13px] break-all text-muted-foreground"
        >
          {info.dataDir}
        </span>
      </div>
      <div aria-hidden className="my-2.5 flex gap-[3px]">
        {used
          .filter(({ size }) => size > 0)
          .map(({ name, size, color }) => (
            <span
              key={name}
              className="h-3.5 min-w-1 rounded-[4px]"
              style={{ flex: `${size} 1 0`, background: color }}
            />
          ))}
      </div>
      <div className="divide-y">
        {used.map(({ name, detail, size, color }) => (
          <div key={name} className="flex min-h-10 items-center gap-2.5 py-1.5">
            <span
              aria-hidden
              className="size-3 shrink-0 rounded-[4px]"
              style={{ background: color }}
            />
            <span className="grid min-w-0 flex-1">
              <span>{name}</span>
              {detail && <span className="text-[13px] text-muted-foreground">{detail}</span>}
            </span>
            <span className="shrink-0 font-semibold tabular-nums">{formatBytes(size)}</span>
          </div>
        ))}
      </div>
    </Card>
  );
}

/** What the data folder holds, and how to keep it small. */
export function StorageDialog({
  settings,
  onSave,
  onClose,
}: {
  settings: SystemSettings;
  onSave: SaveSettings;
  onClose: () => void;
}) {
  const { data: info, error } = useQuery({ queryKey: ["storage"], queryFn: api.storageInfo });
  return (
    <DialogFrame
      open
      onClose={onClose}
      title={t("Storage and photo size")}
      description={t("All data stays on this computer.")}
      className="sm:max-w-[600px]"
      actions={
        <>
          <span className="min-w-0 flex-1 self-center text-[13px] text-muted-foreground">
            {t("Linked photos and videos are never changed.")}
          </span>
          <DoneButton onClick={onClose} />
        </>
      }
    >
      <div className="grid gap-4">
        {info ? <Usage info={info} /> : <LoadError error={error} />}
        <PhotoSizeSetting
          value={settings.photo_size}
          onChange={(photo_size) => onSave({ photo_size })}
        />
        <ShrinkPhotos size={settings.photo_size} />
        <DailyValues />
      </div>
    </DialogFrame>
  );
}
