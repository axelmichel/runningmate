import type { ImportSummary } from "@/bindings/ImportSummary";
import type { ImportRuns, RunEnd, RunKind } from "@/features/import/use-import-runs";
import { api } from "@/lib/api";

import { OPEN_RANGE, type RangeInput } from "./range";
import {
  defaultSince,
  folderSync,
  garminImport,
  garminUpload,
  hasLapsed,
  isLapse,
  sinceTimestamp,
} from "./source-runs";

/** How the syncs are limited, as set up on the page of the connections. */
export type Periods = {
  /** Activities since this day are uploaded. */
  since: string;
  /** Of the import from Garmin Connect. */
  range: RangeInput;
  folderRange: RangeInput;
};

/** What applies while nothing is set up, as when the app is opened. */
export const defaultPeriods = (): Periods => ({
  since: defaultSince(),
  range: OPEN_RANGE,
  folderRange: OPEN_RANGE,
});

/** What a run is started with; `null` if there is nothing to do for it. */
type Prepare = () => Promise<(() => Promise<ImportSummary>) | null>;

/** Only the latest round goes on. */
let round = 0;

/** Leaves out what hasn't started yet; a running one goes on. */
export function stopSyncing() {
  round += 1;
}

/**
 * Syncs Garmin Connect and the folder one after the other, through the same runs as their
 * buttons. A part is left out when its button could do nothing, and waits while another run
 * goes on.
 */
export async function syncSources(
  { runs, start, idle }: ImportRuns,
  { since, range, folderRange }: Periods,
) {
  const own = ++round;
  let lapsed = hasLapsed(runs);
  const isSignedIn = async () => !lapsed && (await api.garminStatus()).signedIn;
  const parts: [RunKind, Prepare][] = [
    ["garminImport", async () => ((await isSignedIn()) ? garminImport(range) : null)],
    [
      "garminUpload",
      async () => {
        const from = sinceTimestamp(since);
        if (!Number.isFinite(from) || !(await isSignedIn())) return null;
        const candidates = await api.garminExportCandidates(from);
        return candidates.length > 0 ? garminUpload(candidates) : null;
      },
    ],
    [
      "folder",
      async () =>
        (await api.folderSyncStatus()).newFiles.length > 0 ? folderSync(folderRange) : null,
    ],
  ];
  for (const [kind, prepare] of parts) {
    let end: RunEnd | null = null;
    // Another run may get in between waiting and starting; then it waits again.
    while (!end) {
      await idle();
      // What can't be found out is told in the row of the run, and the next one goes on.
      const command = await prepare().catch((error: unknown) => () => Promise.reject(error));
      if (own !== round) return;
      if (!command) break;
      end = await start(kind, command);
    }
    lapsed ||= isLapse(end?.error);
  }
}
