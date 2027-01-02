import { useQuery, useQueryClient } from "@tanstack/react-query";
import { open as pickFolder } from "@tauri-apps/plugin-dialog";
import { Folder, SlidersHorizontal } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { DialogFrame } from "@/components/dialog-frame";
import { FormSection } from "@/components/form-parts";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { LoadError } from "@/features/daily-values/parts";
import { useImportRuns } from "@/features/import/use-import-runs";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDateTime } from "@/lib/format";

import { rangeText, type RangeInput } from "./range";
import { DoneButton } from "./range-dialog";
import { RangeFields } from "./range-fields";
import { RunView } from "./run-view";
import { SourceRow } from "./source-row";
import { folderSync } from "./source-runs";

/** Last segment of a folder path ("…/RunGap/Documents/Export" → "Export"). */
function folderName(path: string): string {
  return path.split(/[\\/]/).filter(Boolean).at(-1) ?? path;
}

/** Imports new TCX, GPX and FIT files from a watched folder (e.g. an iCloud export). */
export function FolderRow({
  range,
  onRangeChange,
}: {
  range: RangeInput;
  onRangeChange: (range: RangeInput) => void;
}) {
  const queryClient = useQueryClient();
  const { running, start } = useImportRuns();
  const [isOpen, setOpen] = useState(false);
  const { data: status, error } = useQuery({
    queryKey: ["folderSync"],
    queryFn: api.folderSyncStatus,
  });
  if (!status) return <LoadError error={error} />;
  const { folder } = status;
  const isBusy = running !== null;
  const count = status.newFiles.length;
  const only = rangeText(range);

  const choose = async () => {
    const chosen = await pickFolder({ directory: true, defaultPath: folder ?? undefined });
    if (typeof chosen !== "string") return;
    try {
      queryClient.setQueryData(["folderSync"], await api.setSyncFolder(chosen));
    } catch (e) {
      toast.error(String(e));
    }
  };

  return (
    <>
      <SourceRow
        icon={Folder}
        name={t("Folder")}
        title={folder ?? undefined}
        detail={
          folder
            ? [
                folderName(folder),
                t("{{count}} new file", { count }),
                ...(only ? [t("only {{period}}", { period: only })] : []),
              ].join(" · ")
            : t("Imports new TCX, GPX and FIT files, e.g. an iCloud export of RunGap or HealthFit")
        }
      >
        {folder ? (
          <>
            <Button
              size="xl"
              variant="outline"
              aria-label={t("Set up the folder")}
              title={t("Set up the folder")}
              className="w-11 px-0"
              onClick={() => setOpen(true)}
            >
              <SlidersHorizontal />
            </Button>
            <Button
              size="xl"
              className="px-3.5 text-sm"
              disabled={count === 0 || isBusy}
              onClick={() => void start("folder", folderSync(range))}
            >
              {running === "folder" ? t("Syncing…") : t("Sync")}
            </Button>
          </>
        ) : (
          <Button size="xl" className="px-3.5 text-sm" onClick={() => void choose()}>
            {t("Choose…")}
          </Button>
        )}
      </SourceRow>
      <RunView kind="folder" />
      <DialogFrame
        open={isOpen}
        onClose={() => setOpen(false)}
        title={t("Folder")}
        actions={<DoneButton onClick={() => setOpen(false)} />}
      >
        <div className="grid gap-4">
          <Card className="flex-row items-center gap-3 rounded-[18px] px-4 py-3.5">
            <span className="grid min-w-0 flex-1 gap-0.5">
              <span data-private className="font-medium break-all">
                {folder}
              </span>
              <span className="text-[13px] leading-[18px] text-muted-foreground">
                {t("Last sync: {{date}}", {
                  date: status.lastSync ? formatDateTime(status.lastSync) : t("never"),
                })}
              </span>
            </span>
            <Button
              size="xl"
              variant="outline"
              className="text-sm"
              disabled={isBusy}
              onClick={() => void choose()}
            >
              {t("Choose…")}
            </Button>
          </Card>
          <FormSection title={t("Limit the period")}>
            <Card className="rounded-[18px] px-4 py-3.5">
              <RangeFields
                id="folder"
                value={range}
                onChange={onRangeChange}
                disabled={isBusy}
                hint={t(
                  "Optional. Newest activities are imported first; with dates, the sync time isn't advanced.",
                )}
              />
            </Card>
          </FormSection>
        </div>
      </DialogFrame>
    </>
  );
}
