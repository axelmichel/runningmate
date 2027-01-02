import { useEffect, useEffectEvent } from "react";

import { useImportRuns } from "@/features/import/use-import-runs";
import { api } from "@/lib/api";

import { defaultPeriods, syncSources } from "./keep-in-sync";

/** Syncs once when the app is opened, whatever page is shown, if Keep all in sync is on. */
export function SyncOnOpen() {
  const runs = useImportRuns();
  const sync = useEffectEvent(async () => {
    // Without the settings nothing syncs; the pages that need them tell why.
    const settings = await api.getSettings().catch(() => null);
    if (settings?.keep_in_sync) await syncSources(runs, defaultPeriods());
  });
  useEffect(() => void sync(), []);
  return null;
}
