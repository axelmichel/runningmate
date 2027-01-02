import { Watch } from "lucide-react";
import { useState } from "react";

import { FactCard } from "@/components/form-parts";
import { Button } from "@/components/ui/button";
import { SectionHead } from "@/features/calendar/section";
import { LoadError } from "@/features/daily-values/parts";
import { localDay } from "@/features/dashboard/dashboard";
import { useToday } from "@/features/dashboard/use-today";
import { momentOf } from "@/features/detail/synced-with";
import { useImportRuns } from "@/features/import/use-import-runs";
import { t } from "@/i18n";

import { GarminDialog } from "./garmin-dialog";
import { dayText, rangeText } from "./range";
import { RunView } from "./run-view";
import { SourceRow } from "./source-row";
import type { Garmin } from "./use-garmin";

/** When the last sync was. Those of earlier versions only left the synced day behind. */
function useLastSync({ status }: Garmin): string {
  const today = localDay(useToday());
  if (status?.lastRun) return momentOf(status.lastRun, today);
  return status?.lastSync ? dayText(status.lastSync) : t("never");
}

/** Whether Garmin Connect is connected, and the way to sign in and to set it up. */
export function GarminRow({ garmin }: { garmin: Garmin }) {
  const [isOpen, setOpen] = useState(false);
  const lastSync = useLastSync(garmin);
  if (!garmin.status) return <LoadError error={garmin.error} />;
  return (
    <>
      <SourceRow
        icon={Watch}
        name={t("Garmin Connect")}
        detail={
          garmin.isSignedIn
            ? t("Last sync: {{date}}", { date: lastSync })
            : garmin.hasLapsed
              ? t("Garmin asks you to sign in again")
              : t("Not signed in")
        }
      >
        <Button
          size="xl"
          variant={garmin.isSignedIn ? "outline" : "default"}
          className="px-3.5 text-sm"
          onClick={() => setOpen(true)}
        >
          {garmin.isSignedIn ? t("Set up") : t("Sign in")}
        </Button>
      </SourceRow>
      {isOpen && <GarminDialog garmin={garmin} onClose={() => setOpen(false)} />}
    </>
  );
}

/** What can be imported from Garmin Connect and uploaded to it. */
export function GarminSection({ garmin }: { garmin: Garmin }) {
  const { running } = useImportRuns();
  const lastSync = useLastSync(garmin);
  const { status, candidates } = garmin;
  if (!status) return null;
  const count = candidates?.length ?? 0;
  const only = rangeText(garmin.range);
  return (
    <>
      <SectionHead title={t("Garmin Connect")} />
      {garmin.isSignedIn ? (
        <>
          <FactCard
            label={t("Garmin Connect")}
            facts={[
              { name: t("Last sync"), value: lastSync },
              only
                ? { name: t("Import only"), value: only }
                : {
                    name: t("Next import from"),
                    value: status.lastSync ? dayText(status.lastSync) : t("the beginning"),
                  },
              {
                name: t("Ready to upload"),
                value: candidates ? t("{{count}} activities", { count }) : "–",
              },
            ]}
          />
          <div className="grid grid-cols-2 gap-2">
            <Button
              size="xl"
              className="px-2 text-sm"
              disabled={running !== null}
              onClick={garmin.importNew}
            >
              {running === "garminImport" ? t("Importing…") : t("Import now")}
            </Button>
            <Button
              size="xl"
              variant="outline"
              className="px-2 text-sm"
              disabled={running !== null || count === 0}
              onClick={garmin.upload}
            >
              {running === "garminUpload"
                ? t("Uploading…")
                : count > 0
                  ? t("Upload {{count}}", { count })
                  : t("Nothing to upload")}
            </Button>
          </div>
          <RunView kind="garminImport" />
          <RunView kind="garminUpload" />
        </>
      ) : (
        <p className="text-[13px] leading-[19px] text-muted-foreground">
          {t(
            "Once you are signed in, new Garmin activities are imported, and activities from elsewhere can be uploaded.",
          )}
        </p>
      )}
    </>
  );
}
