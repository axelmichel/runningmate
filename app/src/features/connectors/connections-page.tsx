import { PageBody, PageColumns } from "@/components/page";
import { SectionHead } from "@/features/calendar/section";
import { t } from "@/i18n";

import { FilesSection } from "./files-section";
import { FolderRow } from "./folder-row";
import { GarminRow, GarminSection } from "./garmin-section";
import { IphonePanel } from "./iphone-panel";
import { PendingRoutes } from "./pending-routes";
import { useGarmin } from "./use-garmin";

/** What RunningMate exchanges activities with: the iPhone, Garmin Connect, a folder and files. */
export function ConnectionsPage() {
  const garmin = useGarmin();
  return (
    <PageBody>
      <PageColumns
        first={<IphonePanel />}
        second={
          <>
            <SectionHead title={t("Sources")} />
            <GarminRow garmin={garmin} />
            <FolderRow />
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
