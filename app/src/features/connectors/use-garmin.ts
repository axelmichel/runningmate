import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";

import { useImportRuns } from "@/features/import/use-import-runs";
import { api } from "@/lib/api";

import { OPEN_RANGE, type RangeInput } from "./range";
import {
  defaultSince,
  garminImport,
  garminUpload,
  hasLapsed as haveLapsed,
  sinceTimestamp as timestampOf,
} from "./source-runs";

/** The account with Garmin Connect, what can go to and from it, and how that is limited. */
export function useGarmin() {
  const queryClient = useQueryClient();
  const { runs, start, forget } = useImportRuns();
  const [since, setSince] = useState(defaultSince);
  const [range, setRange] = useState<RangeInput>(OPEN_RANGE);
  const { data: status, error } = useQuery({ queryKey: ["garmin"], queryFn: api.garminStatus });
  // Garmin no longer accepts the stored token, as a run found out.
  const hasLapsed = haveLapsed(runs);
  const isSignedIn = (status?.signedIn ?? false) && !hasLapsed;
  const sinceTimestamp = timestampOf(since);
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
    importNew: () => void start("garminImport", garminImport(range)),
    upload: () => void start("garminUpload", garminUpload(candidates ?? [])),
    /** After signing in or out: what came of earlier runs says nothing about the account now. */
    onAccountChanged: () => {
      forget("garminImport", "garminUpload");
      refresh();
    },
  };
}

export type Garmin = ReturnType<typeof useGarmin>;
