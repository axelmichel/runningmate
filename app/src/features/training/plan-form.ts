import type { Baseline } from "@/bindings/Baseline";
import type { PlanInput } from "@/bindings/PlanInput";
import type { PlanWarning } from "@/bindings/PlanWarning";
import type { Preview } from "@/bindings/Preview";
import type { TrainingTarget } from "@/bindings/TrainingTarget";
import { clock } from "@/features/calendar/period-texts";
import { localDay, parseLocalDay } from "@/features/dashboard/dashboard";
import i18n, { t } from "@/i18n";
import { formatNumber } from "@/lib/format";

import { RACES, plannedKm, targetLabel, type RaceChoice } from "./training-math";

export const LONGEST_RACE = 100;
export const MOST_WEEKS = 52;

/** A new plan as far as it is entered, as `PlanDraft` of the iPhone app. */
export type PlanForm = {
  target: TrainingTarget;
  race: RaceChoice;
  /** km, for another distance. */
  otherKm: number | null;
  /** Seconds, optional. */
  targetTime: number | null;
  start: string;
  weeks: number | null;
  /** 0 = Monday, in order. */
  days: number[];
  longDay: number;
  createGoal: boolean;
};

/** The Monday after `today`, or `today` when it is a Monday. */
export function nextMonday(today = new Date()): string {
  const offset = (8 - today.getDay()) % 7;
  return localDay(new Date(today.getFullYear(), today.getMonth(), today.getDate() + offset));
}

export function emptyPlanForm(today = new Date()): PlanForm {
  return {
    target: "race",
    race: "10",
    otherKm: null,
    targetTime: null,
    start: nextMonday(today),
    weeks: 8,
    days: [1, 3, 6],
    longDay: 6,
    createGoal: false,
  };
}

/** km of the race; `null` without one, or as long as it isn't entered. */
export function raceKm({ target, race, otherKm }: PlanForm): number | null {
  if (target !== "race") return null;
  return RACES.find((known) => known.race === race)?.km ?? otherKm;
}

/** Where the button for more begins without a target time: 6:00 per km, in full 5 minutes. */
export function firstTargetTime(form: PlanForm): number | undefined {
  const km = raceKm(form);
  return km === null ? undefined : Math.max(1, Math.round((km * 360) / 300)) * 300;
}

/**
 * Adds a training day or takes it away. One always stays, and the long run moves to the last one if
 * its day goes.
 */
export function toggleDay(form: PlanForm, day: number): PlanForm {
  const days = form.days.includes(day)
    ? form.days.filter((other) => other !== day)
    : [...form.days, day].sort((a, b) => a - b);
  if (days.length === 0) return form;
  return { ...form, days, longDay: days.includes(form.longDay) ? form.longDay : days.at(-1)! };
}

export type PlanGap = "distance" | "start" | "weeks";

/** What is missing or impossible. */
export function planGaps(form: PlanForm): PlanGap[] {
  const km = raceKm(form);
  const { weeks } = form;
  return [
    ...(form.target === "race" && !(km !== null && km >= 1 && km <= LONGEST_RACE)
      ? (["distance"] as const)
      : []),
    ...(parseLocalDay(form.start) ? [] : (["start"] as const)),
    ...(weeks !== null && weeks >= 1 && weeks <= MOST_WEEKS ? [] : (["weeks"] as const)),
  ];
}

/** Only for a form without gaps. */
export function planInput(form: PlanForm): PlanInput {
  const distance = raceKm(form);
  const targetTime = form.target === "race" ? form.targetTime : null;
  return {
    name: targetLabel({ target: form.target, distance, targetTime }),
    target: form.target,
    distance,
    targetTime,
    start: form.start,
    weeks: form.weeks!,
    days: form.days,
    longDay: form.longDay,
  };
}

const formatted = (day: string, options: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat(i18n.language, options).format(parseLocalDay(day)!);

/** The goal that goes with a plan: "10 km in under 45:00 by January 24". */
export function goalOfPlan({ target, targetTime }: PlanInput, { goalKm, end }: Preview): string {
  const km = plannedKm(goalKm);
  const date = formatted(end, { month: "long", day: "numeric" });
  if (target !== "race") return t("{{km}} km every week until {{date}}", { km, date });
  if (targetTime === null) return t("{{km}} km in one run by {{date}}", { km, date });
  return t("{{km}} km in under {{time}} by {{date}}", { km, date, time: clock(targetTime) });
}

/** The value a warning is about, to go to. */
export type WarnedField = "weeks" | "target" | "targetTime";

export type WarningTexts = {
  title: string;
  text: string;
  /** The button that leads to what can be changed. */
  action?: { label: string; field: WarnedField };
};

/** What a warning says and what helps, as `planWarning` of the iPhone app. */
export function warningTexts(
  warning: PlanWarning,
  input: PlanInput,
  baseline: Baseline,
): WarningTexts {
  const race = `${plannedKm(input.distance ?? 0)} km`;
  switch (warning.code) {
    case "tooShort":
      return {
        title: t("Short plan"),
        text: t("Plans for {{race}} usually take {{usual}} or more. Yours has {{own}}.", {
          race,
          usual: t("{{count}} week", { count: warning.weeks }),
          own: formatNumber(input.weeks),
        }),
        action: { label: t("Change weeks"), field: "weeks" },
      };
    case "lowVolume": {
      const values = {
        race,
        usual: formatNumber(warning.km),
        own: formatNumber(baseline.weeklyKm),
      };
      return {
        title: t("Little running"),
        text: [
          t(
            "{{race}} usually build on about {{usual}} km a week, you run {{own}} at the moment.",
            values,
          ),
          // Of the week of the race alone there is nothing to say.
          ...(input.weeks === 1
            ? []
            : warning.earlier
              ? [t("Before that you ran more, and the plan builds on it.")]
              : [t("The plan starts gently.")]),
        ].join(" "),
      };
    }
    case "noPaces":
      if (input.target !== "race") {
        return {
          title: t("No paces yet"),
          text: t(
            "There are too few runs for paces, so the sessions only have distances. Only for a race can you set a target time that gives them paces.",
          ),
          action: { label: t("Change target"), field: "target" },
        };
      }
      return input.targetTime === null
        ? {
            title: t("No paces yet"),
            text: t(
              "There are too few runs for paces, so the sessions only have distances. With a target time they get paces.",
            ),
            action: { label: t("Set target time"), field: "targetTime" },
          }
        : {
            title: t("No paces yet"),
            text: t(
              "There are too few runs for paces, and this target time gives none, either. Easy and long runs only have distances.",
            ),
            action: { label: t("Change target time"), field: "targetTime" },
          };
    case "ambitious":
      return {
        title: t("Ambitious target time"),
        text: t(
          "{{time}} needs a VO2max of about {{wants}}, yours is {{has}}. The training starts where you are.",
          {
            time: clock(input.targetTime ?? 0),
            wants: formatNumber(warning.vdot),
            has: formatNumber(baseline.vdot),
          },
        ),
        action: { label: t("Change target time"), field: "targetTime" },
      };
  }
}
