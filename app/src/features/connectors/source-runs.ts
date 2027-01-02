import type { ImportRuns } from "@/features/import/use-import-runs";
import { api } from "@/lib/api";

import { toDateRange, type RangeInput } from "./range";

// What the runs of Garmin Connect and of the folder do, started by a button or by itself.

/** Error text the backend uses when the stored Garmin token no longer works. */
const SIGN_IN_REQUIRED = "garmin-sign-in-required";

/** Garmin no longer accepts the stored token, as a run that failed with this found out. */
export const isLapse = (error: string | null | undefined) =>
  error?.includes(SIGN_IN_REQUIRED) ?? false;

export const hasLapsed = (runs: ImportRuns["runs"]) =>
  isLapse(runs.garminImport?.error) || isLapse(runs.garminUpload?.error);

/** "YYYY-MM-DD" 30 days ago: where uploads start unless another day is set. */
export function defaultSince(): string {
  const date = new Date(Date.now() - 30 * 86_400_000);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

/** The start of this day as a Unix timestamp; `NaN` while it is no day. */
export const sinceTimestamp = (since: string) =>
  Math.floor(new Date(`${since}T00:00`).getTime() / 1000);

export const garminImport = (range: RangeInput) => () => api.garminSync(toDateRange(range));

export const garminUpload = (candidates: { id: number }[]) => () =>
  api.garminUpload(candidates.map(({ id }) => id));

export const folderSync = (range: RangeInput) => () => api.syncFolder(toDateRange(range));
