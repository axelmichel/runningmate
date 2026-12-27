import { Activity, Footprints, Star } from "lucide-react";

import type { Goal } from "@/bindings/Goal";
import type { GoalProgress } from "@/bindings/GoalProgress";
import { Card } from "@/components/ui/card";
import { SPORT_COLORS, VIEW_MODES } from "@/features/activities/view-mode";
import { goalsOf, secondsOf, type Period } from "@/features/calendar/period";
import { MoreLink, SectionHead } from "@/features/calendar/section";
import { formatGoalValue, isKnownHere, stepsAsOf, windowPercent } from "@/features/goals/goal-math";
import { useGoalProgress } from "@/features/goals/use-goals";
import { t } from "@/i18n";

import { goalState, noGoalText } from "./value-texts";

function GoalIcon({ goal: { spec, view } }: { goal: Goal }) {
  const look = {
    "aria-hidden": true,
    className: "size-5 shrink-0",
    style: { color: SPORT_COLORS[view] },
  };
  if (spec.metric === "steps") return <Footprints {...look} />;
  const Icon = VIEW_MODES.find(({ mode }) => mode === view && mode !== "All")?.icon ?? Activity;
  return <Icon {...look} />;
}

function Standing({
  progress,
  period,
  today,
  now,
}: {
  progress: GoalProgress;
  period: Period;
  today: string;
  now: number;
}) {
  const { goal, current } = progress;
  const { metric, target } = goal.spec;
  const isKnown = isKnownHere(progress);
  return (
    <div className="grid gap-2 py-3.5" title={stepsAsOf(progress) ?? undefined}>
      <div className="flex items-center gap-2">
        <GoalIcon goal={goal} />
        <span data-private className="min-w-0 flex-1 truncate text-[15px] leading-5 font-semibold">
          {goal.name}
        </span>
        {isKnown && current.achievedAt !== null && (
          <Star aria-hidden className="size-[18px] shrink-0 fill-current text-primary" />
        )}
      </div>
      {isKnown && (
        <div aria-hidden className="h-2 overflow-hidden rounded-full bg-muted">
          <div
            className="h-full rounded-full"
            style={{
              width: `${windowPercent(goal.spec, current)}%`,
              background: SPORT_COLORS[goal.view],
            }}
          />
        </div>
      )}
      <div className="flex flex-wrap justify-between gap-x-3 text-[13px] leading-[18px] text-muted-foreground tabular-nums">
        <span>
          {isKnown && (
            <>
              <span className="font-semibold text-foreground">
                {formatGoalValue(metric, current.value)}
              </span>
              {" / "}
            </>
          )}
          {formatGoalValue(metric, target)}
        </span>
        <span>{goalState(progress, period, today, now)}</span>
      </div>
    </div>
  );
}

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
            <Standing
              key={progress.goal.id}
              progress={progress}
              period={period}
              today={today}
              now={now}
            />
          ))
        )}
      </Card>
    </section>
  );
}
