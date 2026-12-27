import { Star, Target } from "lucide-react";

import type { GoalProgress } from "@/bindings/GoalProgress";
import { Card } from "@/components/ui/card";
import { SPORT_COLORS } from "@/features/activities/view-mode";
import { localDay } from "@/features/dashboard/dashboard";
import { formatGoalValue, isKnownHere, stepsAsOf, windowPercent } from "@/features/goals/goal-math";
import { t } from "@/i18n";

import { dayTitle, openGoalText } from "./period-texts";
import { MoreLink, SectionHead } from "./section";

/** The goals reached in the period, with a star. */
export function ReachedGoals({
  goals,
  isDay,
  today,
}: {
  goals: GoalProgress[];
  /** Whether they are the goals of one day, which needs no naming. */
  isDay: boolean;
  today: string;
}) {
  if (goals.length === 0) return null;
  return (
    <Card className="gap-0 divide-y rounded-[16px] px-3.5 py-0">
      {goals.map(({ goal, current }) => (
        <div key={goal.id} className="flex min-h-14 items-center gap-3 py-2">
          <Star aria-hidden className="size-5 shrink-0 fill-current text-primary" />
          <div className="min-w-0 flex-1">
            <div data-private className="truncate text-[15px] leading-5 font-semibold">
              {goal.name}
            </div>
            <div className="text-[13px] leading-[18px] text-muted-foreground">
              {isDay
                ? t("Reached")
                : t("Reached on {{date}}", {
                    date: dayTitle(localDay(new Date(current.achievedAt! * 1000)), today),
                  })}
            </div>
          </div>
          <div className="shrink-0 text-[15px] font-semibold tabular-nums">
            {formatGoalValue(goal.spec.metric, current.value)}
          </div>
        </div>
      ))}
    </Card>
  );
}

/** The goals that are running and not reached yet; without any goal at all, the way to set one. */
export function OpenGoals({
  goals,
  hasGoals,
  now,
  onGoals,
}: {
  goals: GoalProgress[];
  /** Whether there are any goals, also those not shown here. */
  hasGoals: boolean;
  /** Unix timestamp. */
  now: number;
  onGoals: () => void;
}) {
  if (!hasGoals) {
    return (
      <button
        type="button"
        className="flex h-14 items-center justify-center gap-2 rounded-[16px] border border-dashed text-sm text-muted-foreground outline-none hover:bg-muted/40 hover:text-foreground focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={onGoals}
      >
        <Target className="size-4" />
        {t("Set a goal")}
      </button>
    );
  }
  if (goals.length === 0) return null;
  return (
    <Card className="gap-3 rounded-[18px] px-4 py-3">
      <SectionHead title={t("Open goals")}>
        <MoreLink label={t("Show all")} onClick={onGoals} />
      </SectionHead>
      {goals.map((progress) => {
        const { goal, current } = progress;
        return (
          <div
            key={goal.id}
            title={stepsAsOf(progress) ?? undefined}
            className="grid gap-1.5 text-sm"
          >
            <div className="flex items-baseline justify-between gap-3">
              <span data-private className="min-w-0 truncate">
                {goal.name}
              </span>
              <span className="shrink-0 text-muted-foreground tabular-nums">
                {openGoalText(progress, now)}
              </span>
            </div>
            {isKnownHere(progress) && (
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
          </div>
        );
      })}
    </Card>
  );
}
