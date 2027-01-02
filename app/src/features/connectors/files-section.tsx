import { open as pickFiles } from "@tauri-apps/plugin-dialog";
import { Folder } from "lucide-react";
import { useRef, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { MoreLink, SectionHead } from "@/features/calendar/section";
import { useImportRuns } from "@/features/import/use-import-runs";
import { useFileDrop } from "@/hooks/use-file-drop";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { cn } from "@/lib/utils";

import { OPEN_RANGE, rangeText, toDateRange, type RangeInput } from "./range";
import { RangeDialog } from "./range-dialog";
import { RunView } from "./run-view";

const EXTENSIONS = ["tcx", "gpx", "fit"];
const isActivityFile = (path: string) =>
  EXTENSIONS.includes(path.split(".").pop()?.toLowerCase() ?? "");

/** Imports activity files that are dropped here or picked. */
export function FilesSection() {
  const { running, start } = useImportRuns();
  const [range, setRange] = useState<RangeInput>(OPEN_RANGE);
  const [isLimiting, setLimiting] = useState(false);
  const area = useRef<HTMLElement>(null);
  const only = rangeText(range);

  const importFiles = (files: string[]) =>
    void start("files", () => api.importFiles(files, toDateRange(range)));
  const isOver = useFileDrop(area, (paths) => {
    const files = paths.filter(isActivityFile);
    if (running) toast.info(t("Wait until the running import is over."));
    else if (files.length === 0) toast.info(t("Only TCX, GPX and FIT files can be imported."));
    else importFiles(files);
  });
  const choose = async () => {
    const files = await pickFiles({
      multiple: true,
      filters: [{ name: t("TCX / GPX / FIT files"), extensions: EXTENSIONS }],
    });
    if (files && files.length > 0) importFiles(files);
  };

  return (
    <>
      <div className="mt-2">
        <SectionHead title={t("Files")}>
          <MoreLink label={only ?? t("Limit the period")} onClick={() => setLimiting(true)} />
        </SectionHead>
      </div>
      <section
        ref={area}
        aria-label={t("Files")}
        className={cn(
          "flex flex-col items-center gap-2.5 rounded-[18px] border-2 border-dashed bg-card px-4 py-[26px] text-center",
          isOver && "border-primary bg-primary/10",
        )}
      >
        <Folder aria-hidden className="size-7 text-primary" />
        <p className="text-[15px] font-semibold">{t("Drop TCX, GPX or FIT files here")}</p>
        <Button
          size="xl"
          variant="outline"
          className="px-3.5 text-sm"
          disabled={running !== null}
          onClick={() => void choose()}
        >
          {running === "files" ? t("Importing…") : t("Choose files")}
        </Button>
        <p className="text-[13px] leading-[18px] text-muted-foreground">
          {t("They are copied into RunningMate; the originals stay where they are.")}
        </p>
      </section>
      <RunView kind="files" />
      <RangeDialog
        open={isLimiting}
        onClose={() => setLimiting(false)}
        value={range}
        onChange={setRange}
      />
    </>
  );
}
