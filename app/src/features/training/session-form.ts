import type { PaceRange } from "@/bindings/PaceRange";
import type { RunChoice } from "@/bindings/RunChoice";
import type { SessionChange } from "@/bindings/SessionChange";
import type { SessionInput } from "@/bindings/SessionInput";
import type { SessionKind } from "@/bindings/SessionKind";
import type { Structure } from "@/bindings/Structure";
import type { TrainingSession } from "@/bindings/TrainingSession";
import { parseLocalDay } from "@/features/dashboard/dashboard";

import { hasWork } from "./training-math";

export const LONGEST_SESSION = 200;

/** A session while it is changed or added, by the rules of `SessionForm` of the iPhone app. */
export type SessionForm = {
  date: string;
  kind: SessionKind;
  /** km. */
  distance: number | null;
  /** The ends of the pace in s/km. */
  fast: number | null;
  slow: number | null;
  note: string;
  /** The fast parts, for a kind that has some. */
  reps: number | null;
  rest: number | null;
  minutes: number | null;
  metres: number | null;
  /** Whether the fast parts are as long as a time; `null` as is usual for the kind. */
  timed: boolean | null;
  run: RunChoice;
};

export function sessionForm(session: TrainingSession | undefined, date: string): SessionForm {
  const structure = session?.structure;
  return {
    date: session?.date ?? date,
    kind: session?.kind ?? "easy",
    distance: session?.distance ?? null,
    fast: session?.pace?.fast ?? null,
    slow: session?.pace?.slow ?? null,
    note: session?.note ?? "",
    reps: structure?.reps ?? 4,
    rest: structure?.rest ?? 120,
    minutes: structure?.seconds == null ? 10 : structure.seconds / 60,
    metres: structure?.metres ?? 1000,
    timed: structure ? structure.metres == null : null,
    run: { activityId: session?.activityId ?? null, unlinked: session?.unlinked ?? false },
  };
}

/** Whether each fast part is as long as a time instead of a distance. */
export const isTimed = ({ timed, kind }: SessionForm) => timed ?? kind === "tempo";

function structureOf(form: SessionForm): Structure | null {
  if (!hasWork(form.kind)) return null;
  const parts = { reps: form.reps ?? 0, rest: form.rest ?? 0 };
  if (!isTimed(form)) return form.metres ? { ...parts, metres: form.metres } : null;
  const seconds = Math.round((form.minutes ?? 0) * 60);
  return seconds > 0 ? { ...parts, seconds } : null;
}

/** From the faster to the slower end, whichever was entered first; `null` without both. */
function paceOf({ fast, slow }: SessionForm): PaceRange | null {
  if (fast === null || slow === null) return null;
  return { fast: Math.min(fast, slow), slow: Math.max(fast, slow) };
}

export type SessionGap = "date" | "distance" | "pace" | "repetitions" | "each";

/** What to enter before it can be stored; `days` are the first and last one of the plan. */
export function sessionGap(form: SessionForm, days?: [string, string]): SessionGap | null {
  const { date, distance, fast, slow, kind, reps } = form;
  if (!parseLocalDay(date) || (days && (date < days[0] || date > days[1]))) return "date";
  if (distance === null || distance > LONGEST_SESSION) return "distance";
  if ((fast === null) !== (slow === null)) return "pace";
  if (hasWork(kind) && reps === null) return "repetitions";
  if (hasWork(kind) && structureOf(form) === null) return "each";
  return null;
}

/** Only for a form without a gap. */
export const sessionInput = (form: SessionForm): SessionInput => ({
  date: form.date,
  kind: form.kind,
  distance: form.distance!,
  pace: paceOf(form),
  structure: structureOf(form),
  note: form.note.trim(),
});

const isSame = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);

/**
 * What changes in the stored `session`. Only a change of what it asks for makes it one that was
 * changed by hand, which stays when the plan is adapted.
 */
export function sessionChange(
  session: TrainingSession,
  form: SessionForm,
  skipped: boolean | null = null,
): SessionChange {
  const before = sessionForm(session, session.date);
  const task = sessionInput(form);
  return {
    task: isSame(task, sessionInput(before)) ? null : task,
    run: isSame(form.run, before.run) ? null : form.run,
    skipped,
  };
}
