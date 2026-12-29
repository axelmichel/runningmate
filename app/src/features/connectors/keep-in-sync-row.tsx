import { SwitchRow } from "@/components/form-parts";
import { Card } from "@/components/ui/card";
import { useImportRuns } from "@/features/import/use-import-runs";
import { useSettings } from "@/features/settings/use-settings";
import { t } from "@/i18n";

import { stopSyncing, syncSources, type Periods } from "./keep-in-sync";

/** The switch Keep all in sync; switching it on syncs right away. */
export function KeepInSync({ periods }: { periods: Periods }) {
  const runs = useImportRuns();
  const { settings, save } = useSettings();
  const change = (isOn: boolean) => {
    if (!isOn) {
      stopSyncing();
      save.mutate({ keep_in_sync: false });
      return;
    }
    // A failed save is told by `useSettings`, and nothing syncs then.
    void save.mutateAsync({ keep_in_sync: true }).then(
      () => syncSources(runs, periods),
      () => {},
    );
  };
  return (
    <Card className="rounded-[18px] px-4 py-0.5">
      <SwitchRow
        label={t("Keep all in sync")}
        detail={t(
          "Each time you open RunningMate, it imports from Garmin Connect and uploads to it if you are signed in, and syncs the folder if one is chosen.",
        )}
        isOn={settings?.keep_in_sync ?? false}
        disabled={!settings || save.isPending}
        onChange={change}
      />
    </Card>
  );
}
