import { useState } from "react";

import { PageBody, PageColumns } from "@/components/page";
import { SectionHead } from "@/features/calendar/section";
import { t } from "@/i18n";

import { FilesSection } from "./files-section";
import { FolderRow } from "./folder-row";
import { GarminRow, GarminSection } from "./garmin-section";
import { IphonePanel } from "./iphone-panel";
import { KeepInSync } from "./keep-in-sync-row";
import { PendingRoutes } from "./pending-routes";
import { OPEN_RANGE } from "./range";
import { useGarmin } from "./use-garmin";

/** What RunningMate exchanges activities with: the iPhone, Garmin Connect, a folder and files. */
export function ConnectionsPage() {
  const garmin = useGarmin();
  const [folderRange, setFolderRange] = useState(OPEN_RANGE);
  return (
    <PageBody>
      <PageColumns
        first={<IphonePanel />}
        second={
          <>
            <SectionHead title={t("Sources")} />
            <GarminRow garmin={garmin} />
            <FolderRow range={folderRange} onRangeChange={setFolderRange} />
            <KeepInSync periods={{ since: garmin.since, range: garmin.range, folderRange }} />
            <FilesSection />
          </>
        }
        third={
          <>
            <GarminSection garmin={garmin} />
            <PendingRoutes />
          </>
        }
      />
    </PageBody>
  );
}
