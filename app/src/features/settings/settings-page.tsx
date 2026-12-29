import { useQuery } from "@tanstack/react-query";

import { PageBody, PageColumns } from "@/components/page";
import { LoadError } from "@/features/daily-values/parts";
import { api } from "@/lib/api";

import { AppSection } from "./app-section";
import { DetailsSection } from "./details-section";
import { EquipmentList } from "./equipment-list";
import { PanelSection } from "./panel-section";
import { useSettings } from "./use-settings";
import { NOBODY, useUser } from "./use-user";
import { ZonesSection } from "./zones-section";

/** What the user entered about themselves, their zones, shoes and bikes, and how the app behaves. */
export function SettingsPage() {
  const { user, isPending, error, save } = useUser();
  const { settings, error: settingsError, save: saveSettings } = useSettings();
  const { zoneMethod, hrMin, hrMax, customZones } = user ?? NOBODY;
  const { data: preview } = useQuery({
    queryKey: ["zonePreview", zoneMethod, hrMin, hrMax, customZones],
    queryFn: () => api.previewHeartRateZones(zoneMethod, hrMin, hrMax, customZones),
    enabled: !isPending && !error,
  });
  const isLoaded = !isPending && !error;
  const own = { user, preview, onSave: save.mutate };

  return (
    <PageBody>
      <PageColumns
        first={isLoaded ? <DetailsSection {...own} /> : <LoadError error={error} />}
        second={isLoaded && <ZonesSection {...own} />}
        third={
          <>
            <EquipmentList kind="shoe" />
            <EquipmentList kind="bike" />
            {settings ? (
              <>
                <AppSection settings={settings} onSave={saveSettings.mutate} />
                <PanelSection settings={settings} onSave={saveSettings.mutate} />
              </>
            ) : (
              <LoadError error={settingsError} />
            )}
          </>
        }
      />
    </PageBody>
  );
}
