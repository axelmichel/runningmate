import { Card } from "@/components/ui/card";
import { goalsOf, secondsOf, type Period } from "@/features/calendar/period";
import { MoreLink, SectionHead } from "@/features/calendar/section";
import { stepsAsOf } from "@/features/goals/goal-math";
import { GoalStanding } from "@/features/goals/goal-standing";
import { useGoalProgress } from "@/features/goals/use-goals";
import { t } from "@/i18n";

import { goalState, noGoalText } from "./value-texts";

/** The goals for each day, week or month, as they stand or ended in the one shown. */
export function PeriodGoals({
  period,
  today,
  now,
  onGoals,
}: {
  /** Not a year. */
  period: Period;
  today: string;
  /** Unix timestamp. */
  now: number;
  onGoals: () => void;
}) {
  const end = period.last < today ? secondsOf(period).maxDate : undefined;
  const { data: goals } = useGoalProgress(false, end);
  if (!goals || goals.length === 0 || period.kind === "year") return null;
  const own = goalsOf(goals, period);
  return (
    <section className="grid gap-2">
      <SectionHead title={t("Goals")}>
        <MoreLink label={t("Show all")} onClick={onGoals} />
      </SectionHead>
      <Card className="gap-0 divide-y rounded-[16px] px-3.5 py-0">
        {own.length === 0 ? (
          <p className="py-3.5 text-[13px] text-muted-foreground">{noGoalText(period.kind)}</p>
        ) : (
          own.map((progress) => (
            <div key={progress.goal.id} className="py-3.5" title={stepsAsOf(progress) ?? undefined}>
              <GoalStanding progress={progress} state={goalState(progress, period, today, now)} />
            </div>
          ))
        )}
      </Card>
    </section>
  );
}
