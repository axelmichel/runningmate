import { Card } from "@/components/ui/card";
import { ImportProgressView } from "@/features/import/import-progress";
import { useImportRuns, type RunKind } from "@/features/import/use-import-runs";

/** How far the last run of this kind is or what came of it; nothing before the first. */
export function RunView({ kind }: { kind: RunKind }) {
  const { runs, cancel } = useImportRuns();
  const run = runs[kind];
  if (!run) return null;
  return (
    <Card className="rounded-[18px] px-4 py-3.5">
      <ImportProgressView run={run} onCancel={cancel} />
    </Card>
  );
}
