import { useQuery } from "@tanstack/react-query";
import { useState, type ReactNode } from "react";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { PlanSession } from "@/bindings/PlanSession";
import type { ViewMode } from "@/bindings/ViewMode";
import { PageBody, PageColumns } from "@/components/page";
import { byDay, localDay } from "@/features/dashboard/dashboard";
import { FitnessAndForm } from "@/features/dashboard/fitness-and-form";
import { RecentPhotos } from "@/features/dashboard/recent-photos";
import { SideStats } from "@/features/dashboard/side-stats";
import { useToday } from "@/features/dashboard/use-today";
import { ActivityDetailDialog } from "@/features/detail/activity-detail-dialog";
import { useGoalProgress } from "@/features/goals/use-goals";
import { addDays } from "@/features/training/training-math";
import { useTrainingSessions } from "@/features/training/use-training";
import { useColumns } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { cn } from "@/lib/utils";

import { ActivityCards } from "./activity-cards";
import { DayBand } from "./day-band";
import { DayCard } from "./day-card";
import { NO_SESSIONS, type DayContents } from "./day-label";
import { OpenGoals, ReachedGoals } from "./goals";
import {
  SESSION_REACH,
  dayOfBand,
  goneTo,
  hasLater,
  isIn,
  openGoals,
  periodOf,
  reachedGoals,
  secondsOf,
  sessionsByDay,
  sessionsOf,
  showsTraining,
  totalsOf,
  turned,
  withPicked,
  type Period,
  type Shown,
} from "./period";
import { PeriodCard } from "./period-card";
import { emptyText, periodTitle } from "./period-texts";
import { Sessions } from "./sessions";
import { useActivitiesOf } from "./use-activities";

const NONE = new Set<number>();

/** The sessions of the period, by the day each was run on. */
function useSessionsOf(period: Period, view: ViewMode): PlanSession[] {
  const { data } = useTrainingSessions(
    addDays(period.first, -SESSION_REACH),
    addDays(period.last, SESSION_REACH),
  );
  return data && showsTraining(view) ? sessionsOf(data, period) : NO_SESSIONS;
}

/**
 * The activities of a month, a week or a day, with the goals and the training of that time, and
 * beside them fitness, form and the statistics.
 */
export function PeriodView({
  toolbar,
  shown,
  onShownChange,
  view,
  filter,
  dataDir,
  onHealth,
  onGoals,
  onTraining,
}: {
  toolbar: ReactNode;
  /** Not a year, which has a view of its own. */
  shown: Shown;
  onShownChange: (shown: Shown) => void;
  view: ViewMode;
  filter: ActivityFilter;
  dataDir?: string;
  onHealth: () => void;
  onGoals: () => void;
  onTraining: () => void;
}) {
  const [detailId, setDetailId] = useState<number | null>(null);
  const now = useToday();
  const today = localDay(now);
  const three = useColumns() === 3;

  const { kind, picked } = shown;
  const day = shown.day ?? today;
  const period = periodOf(kind, day);
  const week = periodOf("week", day);
  const isCurrent = isIn(period, today);
  const isPast = period.last < today;
  const end = isPast ? secondsOf(period).maxDate : undefined;

  const rows = useActivitiesOf(period, view, filter);
  // The band names the days beside the one shown, too.
  const contentRows = useActivitiesOf(kind === "day" ? week : period, view, filter);
  const sessions = useSessionsOf(kind === "day" ? week : period, view);
  const thisWeek = useSessionsOf(periodOf("week", today), view);
  const { data: newIds } = useQuery({
    queryKey: ["activities", "new"],
    queryFn: api.newActivities,
  });
  const { data: goals } = useGoalProgress(false, end);

  const contents: DayContents = {
    rows: byDay(contentRows ?? []),
    sessions: sessionsByDay(sessions),
    newIds: newIds ? new Set(newIds) : NONE,
  };
  const isNarrowed = view !== "All" || Object.keys(filter).length > 0;
  const listed = picked ? rows && (contents.rows.get(picked) ?? []) : rows;
  const reached = goals && !picked ? reachedGoals(goals, period, view) : [];

  // Previous and next in the detail window walk through what is listed.
  const index = listed?.findIndex(({ id }) => id === detailId) ?? -1;
  const neighbour = (delta: -1 | 1) => {
    const id = index < 0 ? undefined : listed?.[index + delta]?.id;
    return id === undefined ? undefined : () => setDetailId(id);
  };

  const choice = {
    title: periodTitle(period, today),
    day,
    today,
    onDay: (next: string) => onShownChange(goneTo(shown, next, today)),
    onToday: () => onShownChange(goneTo(shown, today, today)),
  };
  const turning = {
    hasNext: hasLater(period, today),
    onTurn: (direction: -1 | 1) => onShownChange(turned(shown, direction, today)),
  };

  const ofPicked = (picked && contents.sessions.get(picked)) || NO_SESSIONS;
  const training = (title: string, own: PlanSession[]) => (
    <Sessions title={title} sessions={own} today={today} onTraining={onTraining} />
  );
  const reachedCard = <ReachedGoals goals={reached} isDay={kind === "day"} today={today} />;
  const cards = (
    <ActivityCards
      list={JSON.stringify([kind, day, picked, view, filter])}
      rows={listed}
      kind={kind}
      picked={picked}
      newIds={contents.newIds}
      today={today}
      empty={emptyText(picked ? periodOf("day", picked) : period, today, isNarrowed)}
      onUnpick={() => onShownChange({ ...shown, picked: null })}
      onOpen={setDetailId}
    />
  );

  return (
    <>
      <PageBody
        // WebKit paints Leaflet's GPU-composited tiles above the dialog's blurred backdrop
        // and even its content, whatever the z-index; the maps aren't needed behind it.
        className={cn(detailId !== null && "[&_.leaflet-container]:invisible")}
      >
        {toolbar}
        {kind === "day" ? (
          <>
            <DayBand
              {...contents}
              {...turning}
              day={day}
              today={today}
              onDay={(next) => onShownChange(dayOfBand(shown, next, today))}
            />
            <div
              data-columns={three ? 3 : 2}
              className="grid grid-cols-[358px_minmax(0,1fr)] items-start gap-x-6"
            >
              <div className="grid min-w-0 gap-3.5">
                <DayCard {...choice} rows={rows} />
                {reachedCard}
                {training(t("Training"), contents.sessions.get(day) ?? NO_SESSIONS)}
              </div>
              {cards}
            </div>
          </>
        ) : (
          <PageColumns
            first={
              <>
                <PeriodCard
                  {...choice}
                  {...turning}
                  period={period}
                  totals={rows && totalsOf(rows)}
                  picked={picked}
                  onPick={(next) => onShownChange(withPicked(shown, next))}
                  contents={contents}
                />
                {reachedCard}
                {kind === "month" && isCurrent && training(t("Training this week"), thisWeek)}
                {isCurrent && goals && (
                  <OpenGoals
                    goals={openGoals(goals, view)}
                    hasGoals={goals.length > 0}
                    now={Math.floor(now.getTime() / 1000)}
                    onGoals={onGoals}
                  />
                )}
              </>
            }
            second={
              <>
                {kind === "month" && !picked && (
                  <RecentPhotos view={view} filter={filter} until={end} onOpen={setDetailId} />
                )}
                {kind === "week"
                  ? training(t("Training"), picked ? ofPicked : sessions)
                  : training(
                      t("Training"),
                      ofPicked.filter(({ status }) => status.check.verdict === "planned"),
                    )}
                {cards}
              </>
            }
            third={
              <>
                <FitnessAndForm
                  moment={end === undefined ? now : new Date(end * 1000)}
                  onHealth={onHealth}
                />
                <SideStats sport={view} onOpen={setDetailId} />
              </>
            }
          />
        )}
      </PageBody>
      <ActivityDetailDialog
        activityId={detailId}
        onClose={() => setDetailId(null)}
        onPrevious={neighbour(-1)}
        onNext={neighbour(1)}
        dataDir={dataDir}
      />
    </>
  );
}
