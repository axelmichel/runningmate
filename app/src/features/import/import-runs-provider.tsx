import { useQueryClient } from "@tanstack/react-query";
import { listen } from "@tauri-apps/api/event";
import { useMemo, useRef, useState, type ReactNode } from "react";

import type { ImportProgress } from "@/bindings/ImportProgress";
import type { ReadingProgress } from "@/bindings/ReadingProgress";
import { invalidateGoals } from "@/features/goals/goal-math";
import { invalidateSegments } from "@/features/segments/segment-math";
import { invalidateTraining } from "@/features/training/training-math";
import { api } from "@/lib/api";

import {
  ImportRunsContext,
  type ImportRun,
  type ImportRuns,
  type RunKind,
} from "./use-import-runs";

const STARTED: ImportRun = {
  running: true,
  reading: null,
  log: [],
  summary: null,
  error: null,
  cancelling: false,
};

/** What a run can change, beside goals, segments and training. */
const CHANGED = ["activities", "folderSync", "garmin", "garminCandidates"];

/**
 * Runs imports, syncs and uploads and collects their `import://reading` and `import://progress`
 * events. It lies around the pages, so a run goes on and stays in sight whichever page is shown.
 */
export function ImportRunsProvider({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient();
  const [runs, setRuns] = useState<ImportRuns["runs"]>({});
  // At once, while the state only follows with the next render.
  const active = useRef<{ kind: RunKind; over: Promise<void> } | null>(null);

  const value = useMemo<ImportRuns>(() => {
    const change = (kind: RunKind, by: (run: ImportRun) => Partial<ImportRun>) =>
      setRuns((all) => {
        const run = all[kind] ?? STARTED;
        return { ...all, [kind]: { ...run, ...by(run) } };
      });
    return {
      runs,
      running: (Object.keys(runs) as RunKind[]).find((kind) => runs[kind]?.running) ?? null,
      start: async (kind, command) => {
        if (active.current) return null;
        let end!: () => void;
        active.current = { kind, over: new Promise<void>((resolve) => (end = resolve)) };
        change(kind, () => STARTED);
        const listening: (() => void)[] = [];
        try {
          listening.push(
            await listen<ReadingProgress>("import://reading", ({ payload }) =>
              change(kind, () => ({ reading: payload })),
            ),
            await listen<ImportProgress>("import://progress", ({ payload }) =>
              change(kind, ({ log }) => ({ log: [...log, payload] })),
            ),
          );
          const summary = await command();
          change(kind, () => ({ running: false, summary }));
          return { error: null };
        } catch (error) {
          change(kind, () => ({ running: false, error: String(error) }));
          return { error: String(error) };
        } finally {
          active.current = null;
          end();
          listening.forEach((stop) => stop());
          for (const key of CHANGED) void queryClient.invalidateQueries({ queryKey: [key] });
          invalidateSegments(queryClient);
          invalidateGoals(queryClient);
          invalidateTraining(queryClient);
        }
      },
      idle: () => active.current?.over ?? Promise.resolve(),
      cancel: () => {
        if (!active.current) return;
        change(active.current.kind, () => ({ cancelling: true }));
        void api.cancelImport();
      },
      forget: (...kinds) =>
        setRuns((all) => ({
          ...all,
          ...Object.fromEntries(kinds.map((kind) => [kind, undefined])),
        })),
    };
  }, [runs, queryClient]);

  return <ImportRunsContext value={value}>{children}</ImportRunsContext>;
}
