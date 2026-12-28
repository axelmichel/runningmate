import type { QueryClient } from "@tanstack/react-query";

import type { PaceRange } from "@/bindings/PaceRange";
import type { Phase } from "@/bindings/Phase";
import type { PlanStatus } from "@/bindings/PlanStatus";
import type { PlanSummary } from "@/bindings/PlanSummary";
import type { SessionKind } from "@/bindings/SessionKind";
import type { SessionStatus } from "@/bindings/SessionStatus";
import type { Structure } from "@/bindings/Structure";
import type { TrainingPlan } from "@/bindings/TrainingPlan";
import type { TrainingSession } from "@/bindings/TrainingSession";
import type { TrainingTarget } from "@/bindings/TrainingTarget";
import type { Verdict } from "@/bindings/Verdict";
import type { WeekSummary } from "@/bindings/WeekSummary";
import { localDay, parseLocalDay } from "@/features/dashboard/dashboard";
import i18n, { t, tk } from "@/i18n";
import { formatDuration, formatNumber, formatPace } from "@/lib/format";

export const TARGETS: { target: TrainingTarget; label: string }[] = [
  { target: "race", label: tk("Race") },
  { target: "shape", label: tk("Get in shape") },
  { target: "fitness", label: tk("More fitness") },
];

export type RaceChoice = "5" | "10" | "half" | "marathon" | "custom";

export const RACES: { race: RaceChoice; km?: number; label: string }[] = [
  { race: "5", km: 5, label: "5 km" },
  { race: "10", km: 10, label: "10 km" },
  { race: "half", km: 21.0975, label: tk("Half marathon") },
  { race: "marathon", km: 42.195, label: tk("Marathon") },
  { race: "custom", label: tk("Other distance") },
];

export const KIND_LABELS: Record<SessionKind, string> = {
  easy: tk("Easy run"),
  recovery: tk("Recovery run"),
  long: tk("Long run"),
  tempo: tk("Tempo run"),
  intervals: tk("Intervals"),
  race: tk("Race"),
};

/** Whether the fast parts count, not the whole run. */
export const hasWork = (kind: SessionKind) => kind === "tempo" || kind === "intervals";

/** Where it is clear that it is a run. */
export const KIND_CHOICES: Record<SessionKind, string> = {
  easy: tk("Easy"),
  recovery: tk("Recovery"),
  long: tk("Long"),
  tempo: tk("Tempo"),
  intervals: tk("Intervals"),
  race: tk("Race"),
};

/** Whether it is to be run calmly. */
export const isEasy = (kind: SessionKind) =>
  kind === "easy" || kind === "recovery" || kind === "long";

export const KINDS = Object.keys(KIND_LABELS) as SessionKind[];

export const PHASE_LABELS: Record<Phase, string> = {
  base: tk("Base"),
  build: tk("Build"),
  peak: tk("Peak"),
  taper: tk("Taper"),
  recovery: tk("Easier week"),
};

/** "Build, easier". */
export const phaseText = ({ phase, easier }: Pick<WeekSummary, "phase" | "easier">) =>
  [t(PHASE_LABELS[phase]), ...(easier && phase !== "recovery" ? [t("easier")] : [])].join(", ");

export const VERDICT_LABELS: Record<Verdict, string> = {
  planned: tk("Planned"),
  done: tk("Done as planned"),
  partial: tk("Partly done"),
  tooHard: tk("Harder than planned"),
  tooEasy: tk("Easier than planned"),
  missed: tk("Missed"),
  skipped: tk("Skipped"),
};

/** Text colours of the verdicts, those of their signs. */
export const VERDICT_COLORS: Record<Verdict, string> = {
  planned: "text-muted-foreground",
  done: "text-(--verdict-done)",
  partial: "text-(--verdict-partial)",
  tooHard: "text-(--verdict-harder)",
  tooEasy: "text-(--verdict-easier)",
  missed: "text-(--verdict-none)",
  skipped: "text-(--verdict-none)",
};

/** Whether a run did the session in another way than planned. */
export const differs = (verdict: Verdict) =>
  verdict === "partial" || verdict === "tooHard" || verdict === "tooEasy";

/** Short weekday names, Monday (0) first. */
export function weekdayNames(style: "narrow" | "short" | "long" = "short"): string[] {
  const format = new Intl.DateTimeFormat(i18n.language, { weekday: style });
  // 1 January 2024 was a Monday.
  return Array.from({ length: 7 }, (_, i) => format.format(new Date(2024, 0, 1 + i)));
}

/** "YYYY-MM-DD" `days` later (or earlier). */
export function addDays(day: string, days: number): string {
  const date = parseLocalDay(day) ?? new Date();
  return localDay(new Date(date.getFullYear(), date.getMonth(), date.getDate() + days));
}

/** Weekday of a "YYYY-MM-DD", 0 = Monday. */
export function weekdayOf(day: string): number {
  return ((parseLocalDay(day)?.getDay() ?? 1) + 6) % 7;
}

/** Days from `from` to `day`, both "YYYY-MM-DD"; below zero if it is earlier. */
export const daysBetween = (from: string, day: string) =>
  Math.round((parseLocalDay(day)!.getTime() - parseLocalDay(from)!.getTime()) / 86_400_000);

/** The week `today` is in, from 0 on: the first one before the plan, the last one after it. */
export const weekOf = ({ start, weeks }: Pick<TrainingPlan, "start" | "weeks">, today: string) =>
  Math.min(weeks - 1, Math.max(0, Math.floor(daysBetween(start, today) / 7)));

/**
 * The plans side by side, as on the iPhone: the active ones, then those planned, the next one first,
 * then those that ended, the newest first. `plans` are the newest first.
 */
export function plansInRow(plans: PlanSummary[]): PlanSummary[] {
  const of = (status: PlanStatus) => plans.filter((plan) => plan.status === status);
  return [...of("active"), ...of("upcoming").reverse(), ...of("finished")];
}

/** Which of them is shown first; an archived one only if there is no other. */
export const firstPlan = (inRow: PlanSummary[]): number | null =>
  (inRow.find(({ plan }) => !plan.archived) ?? inRow[0])?.plan.id ?? null;

/** "10.5" or "21", as km are planned. */
export function plannedKm(km: number): string {
  const tenths = Math.round(km * 10) / 10;
  return formatNumber(tenths, Number.isInteger(tenths) ? 0 : 1);
}

/** Seconds per km → "M:SS". */
export function formatPaceSeconds(seconds: number | null | undefined): string {
  return formatPace(seconds == null ? null : seconds / 60);
}

export function paceRangeLabel(range: PaceRange): string {
  return `${formatPaceSeconds(range.fast)}–${formatPaceSeconds(range.slow)} /km`;
}

/** "6 × 800 m" or "3 × 10 min". */
export function structureLabel(structure: Structure): string {
  const each =
    structure.metres != null
      ? structure.metres >= 1000 && structure.metres % 1000 === 0
        ? `${formatNumber(structure.metres / 1000)} km`
        : `${formatNumber(structure.metres)} m`
      : `${formatNumber((structure.seconds ?? 0) / 60)} min`;
  return structure.reps > 1 ? `${structure.reps} × ${each}` : each;
}

export const sessionDistance = ({ distance }: Pick<TrainingSession, "distance">) =>
  `${formatNumber(distance, distance % 1 === 0 ? 0 : 1)} km`;

/** How a session is run: "5:10–5:40 /km" or "5 × 1 km @ 3:50–3:56 /km", `null` if that is open. */
export function sessionWork({ pace, structure }: Pick<TrainingSession, "pace" | "structure">) {
  const range = pace && paceRangeLabel(pace);
  if (!structure) return range;
  const work = structureLabel(structure);
  return range ? `${work} @ ${range}` : work;
}

/** What a session asks for: "8 km · 5:10–5:40 /km" or "9 km · 5 × 1 km @ 3:50–3:56 /km". */
export const sessionDetail = (session: Pick<TrainingSession, "distance" | "pace" | "structure">) =>
  [sessionDistance(session), sessionWork(session)].filter(Boolean).join(" · ");

/** What the plan aims for: "10 km in 0:45:00", "Half marathon", "Get in shape". */
export function targetLabel(plan: Pick<TrainingPlan, "target" | "distance" | "targetTime">) {
  if (plan.target !== "race") {
    return t(TARGETS.find((x) => x.target === plan.target)?.label ?? plan.target);
  }
  const race = RACES.find(
    (r) => r.km !== undefined && Math.abs(r.km - (plan.distance ?? 0)) < 0.05,
  );
  const distance = race ? t(race.label) : `${formatNumber(plan.distance, 1)} km`;
  return plan.targetTime
    ? t("{{distance}} in {{time}}", { distance, time: formatDuration(plan.targetTime) })
    : distance;
}

/** One line on how the run did against the session. */
export function checkText(status: SessionStatus): string {
  const { check, run, session } = status;
  const parts = [t(VERDICT_LABELS[check.verdict])];
  if (run) {
    parts.push(
      `${formatNumber(run.distance, 1)} / ${formatNumber(session.distance, 1)} km`,
      `${formatPaceSeconds(run.pace)} /km`,
    );
    if (check.workPace != null) {
      parts.push(t("fastest km {{pace}} /km", { pace: formatPaceSeconds(check.workPace) }));
    }
    if (check.aboveZoneTwo) parts.push(t("heart rate above zone 2"));
  }
  return parts.join(" · ");
}

/** A value of a run beside the one planned; only what is rated has a sign. */
export type Compared = { name: string; planned: string; run: string; sign: Verdict | null };

/** The values of a run beside those planned, as on the iPhone; `zoneTwo` is the upper bound (bpm). */
export function comparison({ session, run, check }: SessionStatus, zoneTwo?: number): Compared[] {
  if (!run) return [];
  const pace = hasWork(session.kind) ? check.workPace : run.pace;
  const rows: Compared[] = [
    {
      name: t("Distance"),
      planned: sessionDistance(session),
      run: `${formatNumber(run.distance, 2)} km`,
      sign: check.verdict === "partial" ? "partial" : check.tooLong ? "tooHard" : "done",
    },
  ];
  if (session.pace && pace != null) {
    rows.push({
      name: hasWork(session.kind) ? t("Fastest km") : t("Pace"),
      planned: paceRangeLabel(session.pace),
      run: `${formatPaceSeconds(pace)} /km`,
      sign:
        session.kind === "race"
          ? null
          : check.tooFast
            ? "tooHard"
            : check.verdict === "tooEasy"
              ? "tooEasy"
              : "done",
    });
  }
  if (isEasy(session.kind) && zoneTwo !== undefined && run.heartRate != null) {
    rows.push({
      name: t("Heart rate", { context: "short" }),
      planned: t("up to {{bpm}}, zone 2", { bpm: zoneTwo }),
      run: formatNumber(run.heartRate),
      sign: check.aboveZoneTwo ? "tooHard" : "done",
    });
  }
  return rows;
}

/** Why a run was not as planned, and what helps; empty when it was. */
export function whyDifferent({ session, check }: SessionStatus): string {
  if (check.verdict === "partial") {
    return session.kind === "race"
      ? t("The run was shorter than the race.")
      : t("You ran less than 80% of the planned distance.");
  }
  if (check.verdict === "tooEasy") return t("Your fastest kilometers were slower than planned.");
  if (check.verdict !== "tooHard") return "";
  return [
    ...(check.aboveZoneTwo ? [t("Your average heart rate was above zone 2.")] : []),
    ...(check.tooFast ? [t("You ran faster than planned.")] : []),
    ...(check.tooLong ? [t("You ran much farther than planned.")] : []),
    ...(check.aboveZoneTwo || check.tooFast
      ? [t("Run easy sessions so calmly that you can still hold a conversation.")]
      : []),
  ].join(" ");
}

export function invalidateTraining(queryClient: QueryClient) {
  void queryClient.invalidateQueries({ queryKey: ["training"] });
}
