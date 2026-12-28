import { useMutation, useQueryClient } from "@tanstack/react-query";
import { CalendarCheck, ExternalLink, Plus, Target } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import type { Phase } from "@/bindings/Phase";
import type { PlanDetail } from "@/bindings/PlanDetail";
import type { PlanStatus } from "@/bindings/PlanStatus";
import type { PlanSummary } from "@/bindings/PlanSummary";
import type { SessionStatus } from "@/bindings/SessionStatus";
import type { WeekSummary } from "@/bindings/WeekSummary";
import { ActionRow } from "@/components/form-parts";
import { PageBody } from "@/components/page";
import { HeadActions } from "@/components/page-head";
import { RenameDialog } from "@/components/rename-dialog";
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/components/ui/alert-dialog";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Checkbox } from "@/components/ui/checkbox";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { SessionMark } from "@/features/calendar/session-mark";
import { dateInYear, dayTitle, longDay, weekdayAndDate } from "@/features/calendar/period-texts";
import { localDay, parseLocalDay } from "@/features/dashboard/dashboard";
import { ActivityPage } from "@/features/detail/activity-page";
import { clickActivity } from "@/features/detail/open-activity";
import { useColumns } from "@/hooks/use-frame";
import { t, tk, withLabel } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { CoachNote } from "./coach-note";
import { PlanWizardDialog } from "./plan-wizard-dialog";
import { SessionDialog } from "./session-dialog";
import {
  KIND_LABELS,
  PHASE_LABELS,
  addDays,
  checkText,
  daysBetween,
  differs,
  firstPlan,
  invalidateTraining,
  paceRangeLabel,
  phaseText,
  plannedKm,
  plansInRow,
  sessionDetail,
  targetLabel,
  weekOf,
  weekdayNames,
} from "./training-math";
import { useTrainingPlan, useTrainingPlans } from "./use-training";

const STATUS_LABELS: Record<PlanStatus, string> = {
  upcoming: tk("Planned"),
  active: tk("Active"),
  finished: tk("Ended"),
};

/** As on the iPhone. */
const PHASE_COLORS: Record<Phase, string> = {
  base: "var(--zone-1)",
  build: "var(--zone-3)",
  peak: "var(--zone-4)",
  taper: "var(--zone-5)",
  recovery: "var(--input)",
};

const statusText = ({ plan, status }: PlanSummary) =>
  plan.archived ? t("Archived") : t(STATUS_LABELS[status]);

function onError(error: unknown) {
  toast.error(t("Could not save: {{error}}", { error: String(error) }));
}

/** Where a plan stands: "Week 4 of 8", "from Mon, Feb 1" or the day it ended. */
function standText({ plan, status }: PlanSummary, today: string): string {
  // Without the year, which it has no room for.
  if (status === "upcoming") return t("from {{day}}", { day: dayTitle(plan.start, plan.start) });
  if (status === "finished") return dateInYear(plan.end, today);
  return t("Week {{week}} of {{weeks}}", { week: weekOf(plan, today) + 1, weeks: plan.weeks });
}

/** When a plan is: "Sun, January 24 · in 31 days", once it ended "Aug 31 – Oct 25 · 8 weeks". */
function datesText({ plan, status }: PlanSummary, today: string): string {
  if (status === "finished") {
    const dates = `${dateInYear(plan.start, today)} – ${dateInYear(plan.end, today)}`;
    return `${dates} · ${t("{{count}} week", { count: plan.weeks })}`;
  }
  const left = daysBetween(today, plan.end);
  const until = left === 0 ? t("Today") : t("in {{count}} days", { count: left });
  return `${weekdayAndDate(plan.end)} · ${until}`;
}

function PlanChip({
  summary,
  today,
  isSelected,
  onClick,
}: {
  summary: PlanSummary;
  today: string;
  isSelected: boolean;
  onClick: () => void;
}) {
  const { plan } = summary;
  return (
    <button
      type="button"
      aria-pressed={isSelected}
      className={cn(
        "min-h-15 w-[210px] shrink-0 rounded-[16px] border bg-card px-3.5 py-2 text-left outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50",
        isSelected && "border-primary bg-primary text-primary-foreground hover:bg-primary/90",
      )}
      onClick={onClick}
    >
      <span data-private className="block truncate text-[15px] leading-5 font-semibold">
        {plan.name}
      </span>
      <span
        className={cn(
          "block truncate text-[13px] leading-[18px]",
          !isSelected && "text-muted-foreground",
        )}
      >
        {plan.archived ? t("Archived") : `${statusText(summary)} · ${standText(summary, today)}`}
      </span>
    </button>
  );
}

/** The phases of a plan as long as their weeks, with a mark at the `current` one. */
function PhaseBar({ weeks, current }: { weeks: WeekSummary[]; current: number | null }) {
  const parts: { phase: Phase; count: number }[] = [];
  for (const { phase } of weeks) {
    const last = parts.at(-1);
    if (last?.phase === phase) last.count += 1;
    else parts.push({ phase, count: 1 });
  }
  const names = withLabel(t("Phases"), parts.map(({ phase }) => t(PHASE_LABELS[phase])).join(", "));
  return (
    <div
      role="img"
      aria-label={names}
      className={cn("relative flex gap-[3px]", current !== null && "pt-3")}
    >
      {parts.map(({ phase, count }, i) => (
        <span
          key={i}
          title={t(PHASE_LABELS[phase])}
          className="min-w-0"
          style={{ flex: `${count} 1 0` }}
        >
          <span className="block h-2.5 rounded-sm" style={{ background: PHASE_COLORS[phase] }} />
          <span
            className={cn(
              "mt-[5px] flex text-xs text-muted-foreground",
              // A last one too long for its week begins further left.
              i === parts.length - 1 && "justify-end",
            )}
          >
            <span
              className={
                i === parts.length - 1 ? "min-w-full shrink-0 whitespace-nowrap" : "truncate"
              }
            >
              {t(PHASE_LABELS[phase])}
            </span>
          </span>
        </span>
      ))}
      {current !== null && (
        <span
          className="absolute top-0 -ml-[5px] border-[5px] border-t-8 border-transparent border-t-foreground"
          style={{ left: `${((2 * current + 1) / weeks.length) * 50}%` }}
        />
      )}
    </div>
  );
}

type Fact = { value: string; name: string; title?: string };

/** Values side by side, below a line. */
function Facts({ facts, nameFirst }: { facts: Fact[]; nameFirst?: boolean }) {
  return (
    <div className="flex gap-2.5 border-t pt-3">
      {facts.map(({ value, name, title }) => (
        <div
          key={name}
          title={title}
          className={cn(
            "flex min-w-0 flex-1 flex-col",
            nameFirst && "flex-col-reverse justify-end",
          )}
        >
          <span
            className={cn(
              "font-semibold whitespace-nowrap tabular-nums",
              nameFirst ? "text-[15px] leading-5" : "text-lg leading-[23px]",
            )}
          >
            {value}
          </span>
          <span className="text-[13px] leading-[18px] text-muted-foreground">{name}</span>
        </div>
      ))}
    </div>
  );
}

function standing({ summary, sessions }: PlanDetail): Fact[] {
  const { plan, status, done, missed, plannedKm: planned, doneKm } = summary;
  if (status === "upcoming") {
    return [
      { value: formatNumber(summary.sessions), name: t("sessions") },
      { value: formatNumber(plan.weeks), name: t("weeks") },
      { value: `${plannedKm(planned)} km`, name: t("planned") },
    ];
  }
  return [
    { value: formatNumber(done), name: t("as planned") },
    {
      value: formatNumber(sessions.filter(({ check }) => differs(check.verdict)).length),
      name: t("differently"),
    },
    { value: formatNumber(missed), name: t("missed", { context: "sessions" }) },
    { value: `${plannedKm(doneKm)} km`, name: t("of {{km}}", { km: plannedKm(planned) }) },
  ];
}

/** The paces of a plan, in rows as they have room. */
function paceRows({ paces, racePace }: PlanDetail): Fact[][] {
  const fact = (name: string, pace: { fast: number; slow: number }): Fact => {
    const title = paceRangeLabel(pace);
    return { name, title, value: title.replace(" /km", "") };
  };
  const race = racePace ? [fact(t("Race"), racePace)] : [];
  if (!paces) return race.length > 0 ? [race] : [];
  const { easy, threshold, interval, marathon } = paces;
  const intervals = fact(t("Intervals"), interval);
  return [
    [fact(t("Easy"), easy), fact(t("Threshold"), threshold), ...(racePace ? race : [intervals])],
    [fact(t("Marathon pace"), marathon), ...(racePace ? [intervals] : [])],
  ];
}

/** The name of a plan, when it is, its phases, how it stands and its paces. */
function PlanCard({ detail, today }: { detail: PlanDetail; today: string }) {
  const { summary, goal, weeks } = detail;
  const { plan, status } = summary;
  const target = targetLabel(plan);
  return (
    <Card className="gap-3.5 rounded-[18px] p-4">
      <div className="flex items-start gap-2.5">
        <div className="min-w-0 flex-1">
          <h2 data-private className="text-xl leading-[26px] font-semibold break-words">
            {plan.name}
          </h2>
          <p className="mt-px text-sm text-muted-foreground">{datesText(summary, today)}</p>
          {plan.name !== target && <p className="text-sm text-muted-foreground">{target}</p>}
        </div>
        <span className="rounded-xl bg-muted px-2.5 text-xs leading-6 font-semibold text-muted-foreground">
          {statusText(summary)}
        </span>
      </div>
      {goal && (
        <Badge variant="outline" title={t("Matching goal")} className="max-w-full">
          <Target />
          <span data-private className="truncate">
            {goal.name}
          </span>
        </Badge>
      )}
      <PhaseBar weeks={weeks} current={status === "active" ? weekOf(plan, today) : null} />
      <Facts facts={standing(detail)} />
      {paceRows(detail).map((facts, i) => (
        <Facts key={i} facts={facts} nameFirst />
      ))}
    </Card>
  );
}

/** A session in its day: its sign, its kind and how far it is, or was. */
function DaySession({
  status,
  today,
  day,
  onOpen,
  onOpenRun,
}: {
  status: SessionStatus;
  today: string;
  /** Beside the sign of the first one. */
  day: string;
  onOpen: () => void;
  onOpenRun: (id: number) => void;
}) {
  const { session, check, run } = status;
  const isRated = run !== null || session.date < today || session.skipped;
  const kind = t(KIND_LABELS[session.kind]);
  const label = [longDay(session.date), kind, sessionDetail(session), checkText(status)].join(", ");
  return (
    <div className={cn("group/session relative grid gap-0.5", session.skipped && "opacity-60")}>
      <button
        type="button"
        aria-label={label}
        title={isRated ? `${sessionDetail(session)}\n${checkText(status)}` : sessionDetail(session)}
        className="absolute -inset-x-[7px] -inset-y-1.5 rounded-xl outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={onOpen}
      />
      <span className="pointer-events-none relative flex items-center justify-between text-xs leading-[18px] text-muted-foreground">
        {day}
        <SessionMark verdict={check.verdict} size={17} className="ml-auto" />
      </span>
      <span className="pointer-events-none relative text-[13px] leading-4 font-semibold break-words hyphens-auto">
        {kind}
      </span>
      <span className="pointer-events-none relative text-xs leading-4 text-muted-foreground tabular-nums">
        {run
          ? t("{{done}} km of {{planned}}", {
              done: plannedKm(run.distance),
              planned: plannedKm(session.distance),
            })
          : `${plannedKm(session.distance)} km`}
      </span>
      {session.note && (
        <span className="pointer-events-none relative truncate text-xs leading-4 text-muted-foreground italic">
          {session.note}
        </span>
      )}
      {run && (
        <button
          type="button"
          className="absolute -right-1 -bottom-1 rounded-md bg-card p-0.5 text-primary opacity-0 transition-opacity outline-none group-hover/session:opacity-100 focus-visible:opacity-100 focus-visible:ring-3 focus-visible:ring-ring/50"
          title={t("Open details")}
          aria-label={t("Open details")}
          onClick={() => onOpenRun(run.id)}
        >
          <ExternalLink className="size-3.5" />
        </button>
      )}
    </div>
  );
}

const WEEK_GRID = "grid grid-cols-[92px_repeat(7,minmax(0,1fr))] gap-1.5";

/** The plan's weeks as rows of seven days, starting on the plan's first weekday. */
function PlanCalendar({
  detail,
  today,
  onOpen,
  onAdd,
  onOpenRun,
}: {
  detail: PlanDetail;
  today: string;
  onOpen: (status: SessionStatus) => void;
  onAdd: (date: string) => void;
  onOpenRun: (id: number) => void;
}) {
  const { plan } = detail.summary;
  const names = weekdayNames("short");
  const firstWeekday = (parseLocalDay(plan.start)!.getDay() + 6) % 7;

  return (
    <Card className="gap-0 rounded-[18px] px-4 py-3.5">
      <div className={cn(WEEK_GRID, "pb-1.5 text-center text-[13px] text-muted-foreground")}>
        <span />
        {names.map((_, i) => (
          <span key={i}>{names[(firstWeekday + i) % 7]}</span>
        ))}
      </div>
      {detail.weeks.map((week) => (
        <div key={week.week} className={cn(WEEK_GRID, "border-t py-[7px]")}>
          <div className="pt-1.5">
            <div className="text-sm font-semibold">
              {t("Week {{week}}", { week: week.week + 1 })}
            </div>
            <div className="text-xs leading-4 text-muted-foreground tabular-nums">
              {phaseText(week)}
              <br />
              {plannedKm(week.doneKm)} / {plannedKm(week.plannedKm)} km
            </div>
          </div>
          {Array.from({ length: 7 }, (_, i) => {
            const date = addDays(week.start, i);
            const sessions = detail.sessions.filter(({ session }) => session.date === date);
            const day = String(parseLocalDay(date)!.getDate());
            const isInPlan = date <= plan.end;
            return (
              <div
                key={date}
                aria-current={date === today ? "date" : undefined}
                className={cn(
                  "group/day relative grid min-h-[86px] content-start gap-2 rounded-xl border border-transparent px-[7px] py-1.5",
                  sessions.length > 0 && "border-border bg-card",
                  date === today && "border-primary ring-1 ring-primary",
                  !isInPlan && "opacity-30",
                )}
              >
                {sessions.length === 0 && (
                  <span className="text-xs leading-[18px] text-muted-foreground">{day}</span>
                )}
                {sessions.map((status, n) => (
                  <DaySession
                    key={status.session.id}
                    status={status}
                    today={today}
                    day={n === 0 ? day : ""}
                    onOpen={() => onOpen(status)}
                    onOpenRun={onOpenRun}
                  />
                ))}
                {isInPlan && (
                  <button
                    type="button"
                    className="absolute top-1.5 left-1/2 flex size-[18px] -translate-x-1/2 items-center justify-center rounded-full bg-muted text-primary opacity-0 transition-opacity outline-none group-hover/day:opacity-100 focus-visible:opacity-100 focus-visible:ring-3 focus-visible:ring-ring/50"
                    title={t("Add session")}
                    aria-label={t("Add session")}
                    onClick={() => onAdd(date)}
                  >
                    <Plus className="size-3" />
                  </button>
                )}
              </div>
            );
          })}
        </div>
      ))}
    </Card>
  );
}

/** What can be done with a plan. */
function Manage({ detail, onDeleted }: { detail: PlanDetail; onDeleted: () => void }) {
  const queryClient = useQueryClient();
  const { plan, status } = detail.summary;
  const [isRenaming, setRenaming] = useState(false);
  const [isDeleting, setDeleting] = useState(false);

  const rename = useMutation({
    mutationFn: (name: string) => api.renameTrainingPlan(plan.id, name),
    onSuccess: () => {
      invalidateTraining(queryClient);
      setRenaming(false);
    },
    onError,
  });
  const adapt = useMutation({
    mutationFn: () => api.adaptTrainingPlan(plan.id),
    onSuccess: () => {
      invalidateTraining(queryClient);
      toast.success(t("Plan adapted to your recent runs"));
    },
    onError,
  });
  const archive = useMutation({
    mutationFn: () => api.archiveTrainingPlan(plan.id, !plan.archived),
    onSuccess: () => invalidateTraining(queryClient),
    onError,
  });
  const remove = useMutation({
    mutationFn: () => api.deleteTrainingPlan(plan.id),
    onSuccess: () => {
      invalidateTraining(queryClient);
      toast.success(t("Training plan deleted"));
      onDeleted();
    },
    onError: (error) => toast.error(t("Could not delete: {{error}}", { error: String(error) })),
  });

  return (
    <div className="grid content-start gap-3.5">
      <Card className="gap-0 divide-y rounded-[18px] py-0 [&>button]:px-4">
        <ActionRow
          label={t("Adapt plan")}
          detail={
            status === "upcoming"
              ? t("Plans again from your recent runs")
              : t("Plans again from today on, changed sessions stay")
          }
          disabled={adapt.isPending || status === "finished"}
          onClick={() => adapt.mutate()}
        />
        <ActionRow
          label={t("Rename")}
          value={plan.name}
          isPrivate
          onClick={() => setRenaming(true)}
        />
        <ActionRow
          label={plan.archived ? t("Restore") : t("Archive")}
          detail={
            plan.archived
              ? t("Shows it among the others again")
              : t("Hides it without deleting anything")
          }
          disabled={archive.isPending}
          onClick={() => archive.mutate()}
        />
      </Card>
      <Button
        variant="ghost"
        size="xl"
        className="justify-self-center text-(--new-label)"
        onClick={() => setDeleting(true)}
      >
        {t("Delete plan")}
      </Button>
      {isRenaming && (
        <RenameDialog
          title={t("Rename plan")}
          name={plan.name}
          isPending={rename.isPending}
          onClose={() => setRenaming(false)}
          onSave={(name) => rename.mutate(name)}
        />
      )}
      <AlertDialog open={isDeleting} onOpenChange={setDeleting}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t("Delete this training plan?")}</AlertDialogTitle>
            <AlertDialogDescription>
              {t(
                "The plan and its sessions are removed; your runs and a matching goal stay. Archive it instead to keep it.",
              )}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>{t("Cancel")}</AlertDialogCancel>
            <AlertDialogAction variant="destructive" onClick={() => remove.mutate()}>
              {t("Delete")}
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  );
}

function PlanView({
  detail,
  today,
  onDeleted,
  onOpenRun,
}: {
  detail: PlanDetail;
  today: string;
  onDeleted: () => void;
  onOpenRun: (id: number) => void;
}) {
  const { plan } = detail.summary;
  const [opened, setOpened] = useState<SessionStatus | null>(null);
  const [adding, setAdding] = useState<string | null>(null);
  const three = useColumns() === 3;

  const card = <PlanCard detail={detail} today={today} />;
  const manage = <Manage detail={detail} onDeleted={onDeleted} />;
  const weeks = (
    <>
      <CoachNote
        planId={plan.id}
        week={weekOf(plan, today)}
        isNow={detail.summary.status === "active"}
      />
      <PlanCalendar
        detail={detail}
        today={today}
        onOpen={setOpened}
        onAdd={setAdding}
        onOpenRun={onOpenRun}
      />
    </>
  );

  return (
    <>
      {/* The weeks need the room of two columns: they go below with only two. */}
      <div
        data-columns={three ? 3 : 2}
        className={cn(
          "grid items-start gap-x-6 gap-y-3.5",
          three
            ? "grid-cols-[358px_minmax(0,1fr)]"
            : "grid-cols-[repeat(2,minmax(0,1fr))] [&>:last-child]:col-span-2",
        )}
      >
        {three ? (
          <div className="grid gap-3.5">
            {card}
            {manage}
          </div>
        ) : (
          <>
            {card}
            {manage}
          </>
        )}
        <div className="grid min-w-0 gap-3.5">{weeks}</div>
      </div>
      <SessionDialog
        open={opened !== null || adding !== null}
        status={opened}
        planId={plan.id}
        date={adding ?? today}
        onClose={() => {
          setOpened(null);
          setAdding(null);
        }}
      />
    </>
  );
}

/** Training plans with their sessions; new plans are made here. */
export function TrainingPage({ dataDir }: { dataDir?: string }) {
  const [today] = useState(() => localDay(new Date()));
  const [showArchived, setShowArchived] = useState(false);
  const [picked, setPicked] = useState<number | null>(null);
  const [wizardOpen, setWizardOpen] = useState(false);
  const [activityId, setActivityId] = useState<number | null>(null);
  const { data, isPending } = useTrainingPlans(showArchived);
  const plans = plansInRow(data ?? []);
  const selected = plans.some((p) => p.plan.id === picked) ? picked : firstPlan(plans);
  const { data: detail } = useTrainingPlan(selected);

  return (
    <>
      <HeadActions>
        <Button size="xl" onClick={() => setWizardOpen(true)}>
          <Plus />
          {t("New training plan")}
        </Button>
      </HeadActions>
      <PageBody>
        <div className="flex items-center justify-between gap-4">
          <div
            role="group"
            aria-label={t("Training plans")}
            className="flex gap-2 overflow-x-auto p-1 -m-1"
          >
            {plans.map((summary) => (
              <PlanChip
                key={summary.plan.id}
                summary={summary}
                today={today}
                isSelected={summary.plan.id === selected}
                onClick={() => setPicked(summary.plan.id)}
              />
            ))}
          </div>
          <Label htmlFor="training-archived" className="shrink-0 font-normal">
            <Checkbox
              id="training-archived"
              checked={showArchived}
              onCheckedChange={(checked) => setShowArchived(checked === true)}
            />
            {t("Show archived")}
          </Label>
        </div>
        {isPending ? (
          <Skeleton className="h-64 w-full" />
        ) : plans.length === 0 ? (
          <div className="flex flex-col items-center gap-2 py-16 text-center text-sm text-muted-foreground">
            <CalendarCheck className="size-8" />
            {t(
              "No training plan yet. Pick a race or a fitness target, and the app plans the sessions from your recent runs.",
            )}
          </div>
        ) : detail ? (
          <PlanView
            key={detail.summary.plan.id}
            detail={detail}
            today={today}
            onDeleted={() => setPicked(null)}
            onOpenRun={(id) => clickActivity(id, setActivityId)}
          />
        ) : (
          <Skeleton className="h-64 w-full" />
        )}
      </PageBody>
      <PlanWizardDialog
        open={wizardOpen}
        onClose={(plan) => {
          setWizardOpen(false);
          if (plan) setPicked(plan.id);
        }}
      />
      <ActivityPage activityId={activityId} onClose={() => setActivityId(null)} dataDir={dataDir} />
    </>
  );
}
