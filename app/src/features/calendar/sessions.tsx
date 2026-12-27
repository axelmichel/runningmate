import type { PlanSession } from "@/bindings/PlanSession";
import type { SessionStatus } from "@/bindings/SessionStatus";
import { Card } from "@/components/ui/card";
import {
  KIND_LABELS,
  VERDICT_LABELS,
  checkText,
  sessionDistance,
  sessionWork,
} from "@/features/training/training-math";
import i18n, { t, withLabel } from "@/i18n";
import { formatNumber } from "@/lib/format";

import { sessionDay } from "./period";
import { dayTitle } from "./period-texts";
import { MoreLink, SectionHead } from "./section";
import { SessionMark } from "./session-mark";

/** "8.42 run", or how it stands without a run. */
const result = ({ run, check }: SessionStatus) =>
  run
    ? t("{{distance}} run", { distance: formatNumber(run.distance, 2) })
    : t(VERDICT_LABELS[check.verdict]).toLocaleLowerCase(i18n.language);

/** Sessions of the training plans, leading to these; nothing while there are none. */
export function Sessions({
  title,
  sessions,
  today,
  onTraining,
}: {
  title: string;
  sessions: PlanSession[];
  today: string;
  onTraining: () => void;
}) {
  if (sessions.length === 0) return null;
  return (
    <section className="grid gap-2.5">
      <SectionHead title={title}>
        <MoreLink label={t("Show plan")} onClick={onTraining} />
      </SectionHead>
      <Card className="gap-0 divide-y rounded-[16px] px-3.5 py-0">
        {sessions.map(({ planName, status }) => (
          <div
            key={status.session.id}
            title={withLabel(planName, checkText(status))}
            className="flex min-h-16 items-center gap-3 py-2"
          >
            <SessionMark verdict={status.check.verdict} size={24} />
            <div className="min-w-0 flex-1">
              <div className="truncate text-[15px] leading-5 font-semibold">
                {t(KIND_LABELS[status.session.kind])}
              </div>
              <div className="truncate text-[13px] leading-[18px] text-muted-foreground">
                {[dayTitle(sessionDay(status), today), sessionWork(status.session)]
                  .filter(Boolean)
                  .join(" · ")}
              </div>
            </div>
            <div className="shrink-0 text-right tabular-nums">
              <div className="text-[15px] leading-5 font-semibold">
                {sessionDistance(status.session)}
              </div>
              <div className="text-[13px] leading-[18px] text-muted-foreground">
                {result(status)}
              </div>
            </div>
          </div>
        ))}
      </Card>
    </section>
  );
}
