import { createContext, useContext } from "react";

import type { ImportProgress } from "@/bindings/ImportProgress";
import type { ImportSummary } from "@/bindings/ImportSummary";
import type { ReadingProgress } from "@/bindings/ReadingProgress";

export type ImportRun = {
  running: boolean;
  /** Files being read before importing (iCloud Drive may download them first). */
  reading: ReadingProgress | null;
  log: ImportProgress[];
  summary: ImportSummary | null;
  error: string | null;
  /** Cancel was requested; the run stops after the current file. */
  cancelling: boolean;
};

export type RunKind = "garminImport" | "garminUpload" | "folder" | "files";

/** How a run ended. */
export type RunEnd = { error: string | null };

export type ImportRuns = {
  /** The last run of each kind, going on or over. */
  runs: Partial<Record<RunKind, ImportRun>>;
  /** They report through the same events and are stopped by the same command, so there is only one. */
  running: RunKind | null;
  /** Does nothing while another one is running, and then says so with `null`. */
  start: (kind: RunKind, command: () => Promise<ImportSummary>) => Promise<RunEnd | null>;
  /** Waits until none is running. */
  idle: () => Promise<void>;
  /** Stops the running one after the current file. */
  cancel: () => void;
  /** Drops what came of these. */
  forget: (...kinds: RunKind[]) => void;
};

export const ImportRunsContext = createContext<ImportRuns | null>(null);

export function useImportRuns(): ImportRuns {
  const runs = useContext(ImportRunsContext);
  if (!runs) throw new Error("useImportRuns must be used within an ImportRunsProvider");
  return runs;
}
