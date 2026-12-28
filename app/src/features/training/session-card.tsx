import { useState } from "react";

import { Card } from "@/components/ui/card";
import { t } from "@/i18n";

import { RunComparison, VerdictLabel } from "./run-comparison";
import { SessionDialog } from "./session-dialog";
import { KIND_LABELS, whyDifferent } from "./training-math";
import { useActivitySession } from "./use-training";

/** The training session an activity did: what was planned beside what was run, and why it differs. */
export function SessionCard({ activityId }: { activityId: number }) {
  const [isOpen, setOpen] = useState(false);
  const { data: found } = useActivitySession(activityId);
  if (!found) return null;
  const { planId, planName, status } = found;
  const { session, check } = status;
  const why = whyDifferent(status);
  return (
    <Card className="gap-2.5 rounded-[18px] p-4">
      <div className="flex flex-wrap items-center justify-between gap-x-2.5 gap-y-1.5">
        <div title={planName}>
          <h3 className="text-[17px] leading-6 font-semibold">{t("Training")}</h3>
          <div className="text-[13px] leading-[18px] text-muted-foreground">
            {t("{{kind}}, week {{n}}", { kind: t(KIND_LABELS[session.kind]), n: session.week + 1 })}
          </div>
        </div>
        <VerdictLabel verdict={check.verdict} />
      </div>
      <RunComparison status={status} />
      {why && <p className="text-sm leading-5">{why}</p>}
      <button
        type="button"
        className="w-fit rounded text-sm font-semibold text-primary outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={() => setOpen(true)}
      >
        {t("Open session")}
      </button>
      <SessionDialog
        open={isOpen}
        status={status}
        planId={planId}
        date={session.date}
        onClose={() => setOpen(false)}
      />
    </Card>
  );
}
