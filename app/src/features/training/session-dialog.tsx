import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import type { RunChoice } from "@/bindings/RunChoice";
import type { SessionStatus } from "@/bindings/SessionStatus";
import { Choices } from "@/components/choice";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { FormSection } from "@/components/form-parts";
import { numberFormat, TIME_FORMAT } from "@/components/stepper-format";
import { StepperRow } from "@/components/stepper-row";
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
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { RadioGroup, RadioGroupItem } from "@/components/ui/radio-group";
import { Textarea } from "@/components/ui/textarea";
import { dateInYear, dayTitle, weekdayAndDate } from "@/features/calendar/period-texts";
import { localDay, parseLocalDay } from "@/features/dashboard/dashboard";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { CoachNote } from "./coach-note";
import { RunComparison, VerdictLabel } from "./run-comparison";
import {
  LONGEST_SESSION,
  isTimed,
  sessionChange,
  sessionForm,
  sessionGap,
  sessionInput,
  type SessionForm,
} from "./session-form";
import {
  KINDS,
  KIND_CHOICES,
  daysBetween,
  formatPaceSeconds,
  hasWork,
  invalidateTraining,
  phaseText,
} from "./training-math";
import { useTrainingPlan } from "./use-training";

type Set = (change: Partial<SessionForm>) => void;

const AUTOMATIC: RunChoice = { activityId: null, unlinked: false };
const NO_RUN: RunChoice = { activityId: null, unlinked: true };
const valueOf = ({ activityId, unlinked }: RunChoice) =>
  activityId !== null ? String(activityId) : unlinked ? "none" : "automatic";

/** Which run did the session: the one matched, another one around its day, or none. */
function Runs({
  id,
  form,
  today,
  set,
}: {
  id: number;
  form: SessionForm;
  today: string;
  set: Set;
}) {
  const { date, distance, run: chosen } = form;
  const { data: runs } = useQuery({
    queryKey: ["training", "runs", id, date, distance, chosen.activityId],
    // Without a distance the nearest run in time is matched.
    queryFn: () => api.trainingRunChoices(id, date, distance ?? 0, chosen.activityId),
    enabled: parseLocalDay(date) !== null,
    placeholderData: (previous) => previous,
  });
  if (!runs) return null;
  const km = (value: number) => `${formatNumber(value, 2)} km`;
  const { automatic, others } = runs;
  const rows = [
    {
      choice: AUTOMATIC,
      label: t("Match automatically"),
      detail: automatic
        ? t("Run of {{day}}, {{distance}}", {
            day: dateInYear(automatic.day, today),
            distance: km(automatic.distance),
          })
        : t("No matching run"),
    },
    ...others.map(({ run, doneFor }) => ({
      choice: { activityId: run.id, unlinked: false },
      label: `${dayTitle(run.day, today)} · ${km(run.distance)}`,
      title: run.title,
      detail:
        doneFor !== null
          ? t("Already belongs to {{day}}", { day: dayTitle(doneFor, today) })
          : run.pace !== null && `${formatPaceSeconds(run.pace)} /km`,
    })),
    {
      choice: NO_RUN,
      label: t("No run for this session"),
      detail: date < today ? t("Then counts as missed") : t("Counts as missed after its day"),
    },
  ];
  return (
    <FormSection title={t("Run")}>
      <Card className="rounded-[18px] px-4 py-0">
        <RadioGroup
          className="gap-0 divide-y"
          aria-label={t("Run")}
          value={valueOf(chosen)}
          onValueChange={(value) =>
            set({ run: rows.find(({ choice }) => valueOf(choice) === value)!.choice })
          }
        >
          {rows.map(({ choice, label, detail, ...row }) => (
            <Label
              key={valueOf(choice)}
              className="flex min-h-14 cursor-pointer items-center gap-3 py-2"
              title={("title" in row && row.title) || undefined}
            >
              <span className="grid min-w-0 flex-1 gap-px">
                <span className="text-[15px] leading-5 font-medium">{label}</span>
                {detail && (
                  <span className="text-[13px] leading-[18px] font-normal text-muted-foreground">
                    {detail}
                  </span>
                )}
              </span>
              <RadioGroupItem value={valueOf(choice)} className="size-[22px]" />
            </Label>
          ))}
        </RadioGroup>
      </Card>
    </FormSection>
  );
}

/** When, how far and how fast; `days` are the first and last one of the plan. */
function Task({ form, days, set }: { form: SessionForm; days?: [string, string]; set: Set }) {
  const { fast, slow, distance } = form;
  const missing = (value: number | null) => (value === null ? t("Still missing") : undefined);
  const pace = { step: 1, unit: "/km", format: TIME_FORMAT, isInCard: true };
  const isOutside = sessionGap(form, days) === "date";
  return (
    <FormSection title={t("Task")}>
      <Card className="gap-0 divide-y rounded-[18px] py-0 pr-3.5 pl-4">
        <div className="flex min-h-15 items-center justify-between gap-3 py-2">
          <Label htmlFor="session-date" className="grid gap-px text-base font-medium">
            {t("Date")}
            {isOutside && (
              <span className="text-[13px] leading-[18px] font-normal text-destructive">
                {t("Must lie within the plan")}
              </span>
            )}
          </Label>
          <Input
            id="session-date"
            type="date"
            min={days?.[0]}
            max={days?.[1]}
            value={form.date}
            aria-invalid={isOutside}
            className="h-11 w-40 rounded-[13px] px-3 text-[15px] md:text-[15px]"
            onChange={(event) => set({ date: event.target.value })}
          />
        </div>
        <StepperRow
          name={t("Distance")}
          detail={
            (distance ?? 0) > LONGEST_SESSION
              ? t("At most {{km}} km", { km: LONGEST_SESSION })
              : missing(distance)
          }
          value={distance}
          step={0.5}
          first={5}
          most={LONGEST_SESSION}
          unit="km"
          isInCard
          // A half marathon has 21.0975 km.
          format={numberFormat(4)}
          onChange={(value) => set({ distance: value })}
        />
        <StepperRow
          {...pace}
          name={t("Pace from")}
          detail={slow === null ? undefined : missing(fast)}
          value={fast}
          first={slow ?? 360}
          most={slow ?? undefined}
          onChange={(value) => set({ fast: value })}
        />
        <StepperRow
          {...pace}
          name={t("Pace to")}
          detail={fast === null ? undefined : missing(slow)}
          value={slow}
          first={fast ?? 360}
          least={fast ?? undefined}
          onChange={(value) => set({ slow: value })}
        />
      </Card>
    </FormSection>
  );
}

const whole = (value: number | null) => (value === null ? null : Math.round(value));

/** The fast parts of a tempo or interval run. */
function Work({ form, set }: { form: SessionForm; set: Set }) {
  const timed = isTimed(form);
  const row = (value: number | null) => ({
    value,
    detail: value === null ? t("Still missing") : undefined,
    isInCard: true,
  });
  return (
    <FormSection title={t("Structure")}>
      <Choices
        label={t("Structure")}
        options={[
          { value: "time", label: t("By time") },
          { value: "distance", label: t("By distance") },
        ]}
        value={timed ? "time" : "distance"}
        onChange={(by) => set({ timed: by === "time" })}
      />
      <Card className="gap-0 divide-y rounded-[18px] py-0 pr-3.5 pl-4">
        <StepperRow
          {...row(form.reps)}
          name={t("Repetitions")}
          step={1}
          unit="×"
          format={numberFormat()}
          onChange={(reps) => set({ reps: whole(reps) })}
        />
        {timed ? (
          <StepperRow
            key="time"
            {...row(form.minutes)}
            name={t("Time each")}
            step={1}
            unit="min"
            format={numberFormat(2)}
            onChange={(minutes) => set({ minutes })}
          />
        ) : (
          <StepperRow
            key="distance"
            {...row(form.metres)}
            name={t("Distance each")}
            step={100}
            unit="m"
            format={numberFormat()}
            onChange={(metres) => set({ metres: whole(metres) })}
          />
        )}
        <StepperRow
          isInCard
          name={t("Rest")}
          value={form.rest || null}
          step={15}
          unit="s"
          empty="0"
          format={numberFormat()}
          onChange={(rest) => set({ rest: whole(rest) })}
        />
      </Card>
    </FormSection>
  );
}

function Session({
  status,
  planId,
  date,
  onClose,
}: {
  status: SessionStatus | null;
  planId: number;
  date: string;
  onClose: () => void;
}) {
  const queryClient = useQueryClient();
  const session = status?.session;
  const [today] = useState(() => localDay(new Date()));
  const [form, setForm] = useState(() => sessionForm(session, date));
  const [isDeleting, setDeleting] = useState(false);
  const { data: detail } = useTrainingPlan(planId);
  const set: Set = (change) => setForm((current) => ({ ...current, ...change }));

  const plan = detail?.summary.plan;
  const gap = sessionGap(form, plan && [plan.start, plan.end]);
  const week =
    detail?.weeks[
      parseLocalDay(form.date) ? Math.floor(daysBetween(detail.weeks[0].start, form.date) / 7) : -1
    ];
  const stand =
    week &&
    `${t("Week {{week}} of {{weeks}}", { week: week.week + 1, weeks: detail.weeks.length })} · ${phaseText(week)}`;

  const onError = (e: unknown) => toast.error(t("Could not save: {{error}}", { error: String(e) }));
  const done = () => {
    invalidateTraining(queryClient);
    onClose();
  };
  const save = useMutation({
    mutationFn: (skipped: boolean | null) =>
      session
        ? api.changeTrainingSession(session.id, sessionChange(session, form, skipped))
        : api.addTrainingSession(planId, sessionInput(form)),
    onSuccess: () => {
      toast.success(t("Session saved"));
      done();
    },
    onError,
  });
  const remove = useMutation({
    mutationFn: () => api.deleteTrainingSession(session!.id),
    onSuccess: done,
    onError,
  });
  const isPending = save.isPending || remove.isPending;
  const canSave = gap === null && !isPending;

  return (
    <DialogFrame
      open
      onClose={onClose}
      title={
        session
          ? parseLocalDay(form.date)
            ? weekdayAndDate(form.date)
            : t("Training")
          : t("New session")
      }
      description={stand}
      onSubmit={() => canSave && save.mutate(null)}
      actions={
        <>
          {session && (
            <Button
              type="button"
              variant="outline"
              className={DIALOG_BUTTON}
              disabled={!canSave}
              onClick={() => save.mutate(!session.skipped)}
            >
              {session.skipped ? t("Not skipped") : t("Skip")}
            </Button>
          )}
          <Button type="submit" className={`${DIALOG_BUTTON} ml-auto`} disabled={!canSave}>
            {session ? t("Save") : t("Add session")}
          </Button>
        </>
      }
    >
      <div className="grid gap-4">
        {status?.run && (
          <Card className="gap-1.5 rounded-[18px] px-4 pt-3.5 pb-2">
            <VerdictLabel verdict={status.check.verdict} />
            <RunComparison status={status} />
          </Card>
        )}
        {status?.run && <CoachNote planId={planId} sessionId={status.session.id} />}
        {session && <Runs id={session.id} form={form} today={today} set={set} />}
        <FormSection title={t("Kind")}>
          <Choices
            label={t("Kind")}
            options={KINDS.map((kind) => ({ value: kind, label: t(KIND_CHOICES[kind]) }))}
            value={form.kind}
            onChange={(kind) => set({ kind })}
          />
        </FormSection>
        <Task form={form} days={plan && [plan.start, plan.end]} set={set} />
        {hasWork(form.kind) && <Work form={form} set={set} />}
        <FormSection title={t("Note")}>
          <Textarea
            aria-label={t("Note")}
            rows={2}
            placeholder={t("For example: a lap in the park")}
            className="rounded-[13px] bg-card"
            value={form.note}
            onChange={(event) => set({ note: event.target.value })}
          />
        </FormSection>
        {session && (
          <Button
            type="button"
            variant="ghost"
            className={`${DIALOG_BUTTON} justify-self-center text-(--new-label)`}
            disabled={isPending}
            onClick={() => setDeleting(true)}
          >
            {t("Delete session")}
          </Button>
        )}
      </div>
      <AlertDialog open={isDeleting} onOpenChange={setDeleting}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t("Delete session?")}</AlertDialogTitle>
            <AlertDialogDescription>
              {t("It disappears from the plan. Your runs stay.")}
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
    </DialogFrame>
  );
}

/** A session with its run and what it asks for, to change it, or with `status` null a new one. */
export function SessionDialog({
  open,
  status,
  planId,
  date,
  onClose,
}: {
  open: boolean;
  status: SessionStatus | null;
  planId: number;
  /** Of a new one. */
  date: string;
  onClose: () => void;
}) {
  return open ? <Session status={status} planId={planId} date={date} onClose={onClose} /> : null;
}
