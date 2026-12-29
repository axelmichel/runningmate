import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";

import { useImportRuns } from "@/features/import/use-import-runs";
import { api } from "@/lib/api";

import { OPEN_RANGE, toDateRange, type RangeInput } from "./range";

/** Error text the backend uses when the stored Garmin token no longer works. */
const SIGN_IN_REQUIRED = "garmin-sign-in-required";

/** "YYYY-MM-DD" for a date input, `days` days ago. */
function daysAgo(days: number): string {
  const date = new Date(Date.now() - days * 86_400_000);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

/** The account with Garmin Connect, what can go to and from it, and how that is limited. */
export function useGarmin() {
  const queryClient = useQueryClient();
  const { runs, start, forget } = useImportRuns();
  const [since, setSince] = useState(() => daysAgo(30));
  const [range, setRange] = useState<RangeInput>(OPEN_RANGE);
  const { data: status, error } = useQuery({ queryKey: ["garmin"], queryFn: api.garminStatus });
  // Garmin no longer accepts the stored token, as a run found out.
  const hasLapsed = [runs.garminImport, runs.garminUpload].some((run) =>
    run?.error?.includes(SIGN_IN_REQUIRED),
  );
  const isSignedIn = (status?.signedIn ?? false) && !hasLapsed;
  const sinceTimestamp = Math.floor(new Date(`${since}T00:00`).getTime() / 1000);
  const { data: candidates } = useQuery({
    queryKey: ["garminCandidates", sinceTimestamp],
    queryFn: () => api.garminExportCandidates(sinceTimestamp),
    enabled: isSignedIn && Number.isFinite(sinceTimestamp),
  });
  const refresh = () => {
    void queryClient.invalidateQueries({ queryKey: ["garmin"] });
    void queryClient.invalidateQueries({ queryKey: ["garminCandidates"] });
  };

  return {
    status,
    error,
    hasLapsed,
    isSignedIn,
    since,
    setSince,
    range,
    setRange,
    /** The activities that can be uploaded; nothing until it is known. */
    candidates,
    importNew: () => void start("garminImport", () => api.garminSync(toDateRange(range))),
    upload: () => {
      const ids = (candidates ?? []).map(({ id }) => id);
      void start("garminUpload", () => api.garminUpload(ids));
    },
    /** After signing in or out: what came of earlier runs says nothing about the account now. */
    onAccountChanged: () => {
      forget("garminImport", "garminUpload");
      refresh();
    },
  };
}

export type Garmin = ReturnType<typeof useGarmin>;
