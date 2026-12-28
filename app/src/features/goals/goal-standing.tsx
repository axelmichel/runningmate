import { Activity, Footprints, Star } from "lucide-react";
import type { ReactNode } from "react";

import type { Goal } from "@/bindings/Goal";
import type { GoalProgress } from "@/bindings/GoalProgress";
import { SPORT_COLORS, VIEW_MODES } from "@/features/activities/view-mode";

import { formatGoalValue, isKnownHere, windowPercent } from "./goal-math";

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

/** The name of a goal and how far it is in its current period, with `state` in words. */
export function GoalStanding({
  progress,
  state,
  badge,
}: {
  progress: GoalProgress;
  state: string;
  /** Beside the name. */
  badge?: ReactNode;
}) {
  const { goal, current } = progress;
  const { metric, target } = goal.spec;
  const isKnown = isKnownHere(progress);
  return (
    <div className="grid gap-2">
      <div className="flex items-center gap-2">
        <GoalIcon goal={goal} />
        <span data-private className="min-w-0 flex-1 truncate text-[15px] leading-5 font-semibold">
          {goal.name}
        </span>
        {badge}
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
        <span>{state}</span>
      </div>
    </div>
  );
}
