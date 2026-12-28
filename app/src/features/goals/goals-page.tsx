import { Star, Target } from "lucide-react";
import { useState, type ReactNode } from "react";

import type { Goal } from "@/bindings/Goal";
import type { GoalProgress } from "@/bindings/GoalProgress";
import type { GoalStatus } from "@/bindings/GoalStatus";
import { PageBody, WideColumns } from "@/components/page";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Checkbox } from "@/components/ui/checkbox";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { SportChoices } from "@/features/activities/sport-choices";
import { SPORT_COLORS, type ViewMode } from "@/features/activities/view-mode";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { ActivityPage } from "@/features/detail/activity-page";
import { clickActivity } from "@/features/detail/open-activity";
import { useColumns } from "@/hooks/use-frame";
import { t, tk, withLabel } from "@/i18n";
import { formatDate, formatDuration, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import {
  describeGoal,
  formatGoalValue,
  goalHint,
  isKnownHere,
  stepsAsOf,
  streakText,
  windowLabel,
  windowPercent,
} from "./goal-math";
import { GoalPanel } from "./goal-panel";
import { GoalStanding } from "./goal-standing";
import { useGoalProgress } from "./use-goals";

/** Of a goal that doesn't repeat. */
const STATUS_LABELS: Record<GoalStatus, string> = {
  upcoming: tk("Not started yet"),
  active: tk("Not reached yet"),
  achieved: tk("Reached"),
  missed: tk("Missed"),
  ended: tk("Ended"),
};

function Fact({ label, value }: { label: string; value: string }) {
  return (
    <div className="min-w-0 flex-1">
      <div className="text-[13px] leading-[18px] text-muted-foreground">{label}</div>
      <div className="text-base leading-[21px] font-semibold tabular-nums">{value}</div>
    </div>
  );
}

/** Earlier windows, oldest left, full where the target was reached. */
function History({ progress }: { progress: GoalProgress }) {
  const { spec, view } = progress.goal;
  const windows = [...progress.history].reverse();
  if (windows.length === 0) return null;
  return (
    <div role="group" aria-label={t("Earlier periods")} className="flex h-11 items-end gap-1">
      {windows.map((window) => {
        const label = withLabel(
          windowLabel(spec, window),
          formatGoalValue(spec.metric, window.value),
        );
        return (
          <div key={window.start} title={label} className="flex h-full flex-1 items-end">
            <div
              role="img"
              aria-label={label}
              // Still to be seen for a period without anything.
              className="min-h-1 w-full rounded-sm"
              style={{
                height: `${windowPercent(spec, window)}%`,
                background: SPORT_COLORS[view],
                opacity: window.achievedAt !== null ? 1 : 0.35,
              }}
            />
          </div>
        );
      })}
    </div>
  );
}

/** What the goal asks for unless its name says it, its dates and its current period. */
function Dates({ progress }: { progress: GoalProgress }) {
  const { goal, current } = progress;
  const words = describeGoal(goal.spec);
  const day = (date: string) => formatDate(parseLocalDay(date)!.getTime() / 1000);
  const range = goal.end
    ? `${day(goal.start)} – ${day(goal.end)}`
    : t("Since {{date}}", { date: day(goal.start) });
  const asOf = stepsAsOf(progress);
  return (
    <div className="text-[13px] leading-[18px] text-muted-foreground">
      <p>{[...(goal.name === words ? [] : [words]), range].join(" · ")}</p>
      {goal.spec.repeat && <p>{withLabel(t("Now"), windowLabel(goal.spec, current))}</p>}
      {asOf && <p>{asOf}</p>}
    </div>
  );
}

function GoalCard({
  progress,
  now,
  isEdited,
  onEdit,
  onOpenActivity,
}: {
  progress: GoalProgress;
  now: number;
  isEdited: boolean;
  onEdit: () => void;
  onOpenActivity: (id: number) => void;
}) {
  const { goal, current, status, lastHit, bestDuration } = progress;
  const { spec } = goal;
  const isKnown = isKnownHere(progress);
  const isBestSoFar = spec.perActivity && current.achievedAt === null && current.value > 0;
  const state = isKnown
    ? [...(isBestSoFar ? [t("best so far")] : []), goalHint(progress, now)]
        .filter(Boolean)
        .join(" · ")
    : t("State on the iPhone");

  return (
    <Card
      className={cn(
        "min-w-0 content-start gap-3.5 rounded-[18px] p-4",
        goal.archived && "opacity-70",
        isEdited && "border-primary",
      )}
    >
      <GoalStanding
        progress={progress}
        state={state}
        badge={goal.archived && <Badge variant="outline">{t("Archived")}</Badge>}
      />
      <Dates progress={progress} />
      <History progress={progress} />
      {(spec.metric !== "steps" || bestDuration !== null) && (
        <div className="flex gap-3">
          <Fact label={t("Activities with a star")} value={formatNumber(progress.hits)} />
          {bestDuration !== null && (
            <Fact label={t("Best time")} value={formatDuration(bestDuration)} />
          )}
        </div>
      )}
      {lastHit && (
        <button
          type="button"
          title={t("Open details")}
          className="flex w-fit max-w-full items-center gap-1.5 rounded-md text-left text-[13px] text-muted-foreground outline-none hover:text-foreground focus-visible:ring-3 focus-visible:ring-ring/50"
          onClick={() => onOpenActivity(lastHit.id)}
        >
          <Star aria-hidden className="size-3.5 shrink-0 fill-current text-primary" />
          <span data-private className="truncate">
            {lastHit.title || t("Activity")} · {formatDate(lastHit.date)}
          </span>
        </button>
      )}
      <div className="flex items-start gap-3 border-t pt-3">
        {spec.repeat ? (
          // Unknown steps can't be counted.
          isKnown && (
            <>
              <Fact
                label={t("Reached")}
                value={t("{{value}} of {{target}}", {
                  value: formatNumber(progress.achieved),
                  target: formatNumber(progress.windows),
                })}
              />
              <Fact label={t("In a row")} value={streakText(spec, progress.streak)} />
            </>
          )
        ) : (
          <>
            {isKnown && <Fact label={t("Status")} value={t(STATUS_LABELS[status])} />}
            <Fact label={t("Period")} value={windowLabel(spec, current)} />
          </>
        )}
        <Button
          size="xl"
          variant="outline"
          aria-pressed={isEdited}
          className="-my-1 ml-auto px-3 text-sm text-primary"
          onClick={onEdit}
        >
          {t("Edit")}
        </Button>
      </div>
    </Card>
  );
}

/** Every goal with its progress, by sport; at the right they are made and changed. */
export function GoalsPage({ dataDir }: { dataDir?: string }) {
  const [now] = useState(() => Math.floor(Date.now() / 1000));
  const [view, setView] = useState<ViewMode>("All");
  const [showArchived, setShowArchived] = useState(false);
  const [editing, setEditing] = useState<Goal | null>(null);
  const [activityId, setActivityId] = useState<number | null>(null);
  const { data: goals, isPending } = useGoalProgress(showArchived);
  const shown = (goals ?? []).filter((p) => view === "All" || p.goal.view === view);

  return (
    <>
      <PageBody>
        <div className="flex flex-wrap items-center justify-between gap-4">
          <SportChoices value={view} onChange={setView} />
          <Label htmlFor="goals-archived" className="font-normal">
            <Checkbox
              id="goals-archived"
              checked={showArchived}
              onCheckedChange={(checked) => setShowArchived(checked === true)}
            />
            {t("Show archived")}
          </Label>
        </div>
        <WideColumns
          wide={
            isPending ? (
              <Skeleton className="h-64 w-full" />
            ) : shown.length === 0 ? (
              <div className="flex flex-col items-center gap-2 py-16 text-center text-sm text-muted-foreground">
                <Target className="size-8" />
                {view === "All"
                  ? t("No goals yet. Set one for a distance, a time, a climb, activities or steps.")
                  : t("No goals for this sport.")}
              </div>
            ) : (
              <GoalCards>
                {shown.map((progress) => (
                  <GoalCard
                    key={progress.goal.id}
                    progress={progress}
                    now={now}
                    isEdited={progress.goal.id === editing?.id}
                    onEdit={() => setEditing(progress.goal)}
                    onOpenActivity={(id) => clickActivity(id, setActivityId)}
                  />
                ))}
              </GoalCards>
            )
          }
          side={<GoalPanel goal={editing} onDone={() => setEditing(null)} />}
        />
      </PageBody>
      <ActivityPage activityId={activityId} onClose={() => setActivityId(null)} dataDir={dataDir} />
    </>
  );
}

/** In as many columns as there is room for beside the panel. */
function GoalCards({ children }: { children: ReactNode }) {
  return (
    <div
      className={cn(
        "grid items-start gap-x-6 gap-y-3.5",
        useColumns() === 3 ? "grid-cols-2" : "grid-cols-[minmax(0,1fr)]",
      )}
    >
      {children}
    </div>
  );
}
