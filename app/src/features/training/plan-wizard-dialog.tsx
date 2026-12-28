import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { TriangleAlert } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import type { Baseline } from "@/bindings/Baseline";
import type { PlanInput } from "@/bindings/PlanInput";
import type { Preview } from "@/bindings/Preview";
import type { TrainingPlan } from "@/bindings/TrainingPlan";
import { Choices } from "@/components/choice";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { FormSection, SwitchRow } from "@/components/form-parts";
import { numberFormat, TIME_FORMAT } from "@/components/stepper-format";
import { StepperRow } from "@/components/stepper-row";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Skeleton } from "@/components/ui/skeleton";
import { dayTitle, weekdayAndDate } from "@/features/calendar/period-texts";
import { invalidateGoals } from "@/features/goals/goal-math";
import { t, withLabel } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import {
  LONGEST_RACE,
  MOST_WEEKS,
  emptyPlanForm,
  firstTargetTime,
  goalOfPlan,
  planGaps,
  planInput,
  toggleDay,
  warningTexts,
  type PlanForm,
  type PlanGap,
  type WarnedField,
} from "./plan-form";
import {
  KIND_LABELS,
  RACES,
  TARGETS,
  invalidateTraining,
  isEasy,
  phaseText,
  plannedKm,
  weekdayNames,
} from "./training-math";

type StepProps = {
  form: PlanForm;
  set: (change: Partial<PlanForm>) => void;
  gaps: PlanGap[];
  /** The value a warning led to. */
  focus: WarnedField | null;
};

const whole = (value: number | null) => (value === null ? null : Math.round(value));

function TargetStep({ form, set, gaps, focus }: StepProps) {
  return (
    <>
      <FormSection title={t("Training for")}>
        <Choices
          label={t("Training for")}
          options={TARGETS.map(({ target, label }) => ({ value: target, label: t(label) }))}
          value={form.target}
          onChange={(target) => set({ target })}
        />
      </FormSection>
      {form.target === "race" && (
        <>
          <FormSection title={t("Distance")}>
            <Choices
              label={t("Distance")}
              options={RACES.map(({ race, label }) => ({ value: race, label: t(label) }))}
              value={form.race}
              onChange={(race) => set({ race })}
            />
          </FormSection>
          {form.race === "custom" && (
            <StepperRow
              name={t("Distance")}
              detail={
                gaps.includes("distance")
                  ? t("{{from}} to {{to}} km", { from: 1, to: LONGEST_RACE })
                  : undefined
              }
              value={form.otherKm}
              step={1}
              most={LONGEST_RACE}
              unit="km"
              format={numberFormat(2)}
              onChange={(otherKm) => set({ otherKm })}
            />
          )}
          <StepperRow
            name={t("Target time")}
            detail={t("Optional")}
            value={form.targetTime}
            step={30}
            first={firstTargetTime(form)}
            format={TIME_FORMAT}
            autoFocus={focus === "targetTime"}
            onChange={(targetTime) => set({ targetTime: whole(targetTime) })}
          />
        </>
      )}
    </>
  );
}

function ScheduleStep({ form, set, gaps, focus }: StepProps) {
  const [short, long] = [weekdayNames("short"), weekdayNames("long")];
  return (
    <>
      <FormSection title={t("Period")}>
        <Card className="gap-0 divide-y rounded-[18px] py-0 pr-3.5 pl-4">
          <div className="flex min-h-15 items-center justify-between gap-3 py-2">
            <Label htmlFor="plan-start" className="text-base font-medium">
              {t("Start")}
            </Label>
            <Input
              id="plan-start"
              type="date"
              value={form.start}
              aria-invalid={gaps.includes("start")}
              className="h-11 w-40 rounded-[13px] px-3 text-[15px] md:text-[15px]"
              onChange={(event) => set({ start: event.target.value })}
            />
          </div>
          <StepperRow
            name={t("Weeks")}
            detail={
              gaps.includes("weeks")
                ? t("{{from}} to {{to}}", { from: 1, to: MOST_WEEKS })
                : undefined
            }
            value={form.weeks}
            step={1}
            most={MOST_WEEKS}
            isInCard
            format={numberFormat()}
            autoFocus={focus === "weeks"}
            onChange={(weeks) => set({ weeks: whole(weeks) })}
          />
        </Card>
      </FormSection>
      <FormSection title={t("Training days")}>
        <div className="grid grid-cols-7 gap-1.5">
          {short.map((name, day) => {
            const isOn = form.days.includes(day);
            return (
              <button
                key={day}
                type="button"
                aria-pressed={isOn}
                aria-label={long[day]}
                className={cn(
                  "h-12 rounded-[13px] border bg-card text-[15px] font-medium outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50",
                  isOn && "border-primary bg-primary text-primary-foreground hover:bg-primary/90",
                )}
                onClick={() => set(toggleDay(form, day))}
              >
                {name}
              </button>
            );
          })}
        </div>
      </FormSection>
      <FormSection title={t("Long run on")}>
        <Choices
          label={t("Long run on")}
          options={form.days.map((day) => ({
            value: day,
            label: long[day].charAt(0).toLocaleUpperCase() + long[day].slice(1),
          }))}
          value={form.longDay}
          onChange={(longDay) => set({ longDay })}
        />
        {form.target === "race" && (
          <p className="text-[13px] leading-[18px] text-muted-foreground">
            {t("The race is on this day of the last week")}
          </p>
        )}
      </FormSection>
    </>
  );
}

/** What may make a plan less good, and a way to where it can be changed. It keeps none from being made. */
function Warnings({
  preview,
  input,
  baseline,
  onAction,
}: {
  preview: Preview;
  input: PlanInput;
  baseline: Baseline;
  onAction: (field: WarnedField) => void;
}) {
  if (preview.warnings.length === 0) return null;
  return (
    <Card className="gap-0 divide-y rounded-[18px] px-4 py-1">
      {preview.warnings.map((warning) => {
        const { title, text, action } = warningTexts(warning, input, baseline);
        return (
          <div key={warning.code} className="flex gap-3 py-3">
            <TriangleAlert aria-hidden className="mt-px size-5 shrink-0 text-(--verdict-partial)" />
            <div className="min-w-0 flex-1">
              <h3 className="text-[15px] leading-5 font-semibold">{title}</h3>
              <p className="mt-0.5 text-sm text-muted-foreground">{text}</p>
              {action && (
                <button
                  type="button"
                  className="mt-2 rounded-sm text-sm font-semibold text-primary outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/50"
                  onClick={() => onAction(action.field)}
                >
                  {action.label}
                </button>
              )}
            </div>
          </div>
        );
      })}
    </Card>
  );
}

/** What the plan starts from. */
function BaselineCard({ baseline }: { baseline: Baseline }) {
  const runs = Math.round(baseline.runsPerWeek * 10) / 10;
  const facts = [
    { value: `${formatNumber(baseline.weeklyKm)} km`, name: t("a week") },
    { value: t("{{count}} run", { count: runs, value: plannedKm(runs) }), name: t("a week") },
    {
      value: baseline.longestKm > 0 ? `${plannedKm(baseline.longestKm)} km` : "–",
      name: t("longest"),
    },
    { value: baseline.vdot === null ? "–" : formatNumber(baseline.vdot), name: "VO2max" },
  ];
  return (
    <Card className="gap-2.5 rounded-[18px] px-4 py-3.5">
      <h3 className="text-[15px] leading-5 font-semibold">{t("Your last 6 months")}</h3>
      <div className="grid grid-cols-4 gap-2.5">
        {facts.map(({ value, name }, i) => (
          <div key={i}>
            <div className="text-[17px] leading-[22px] font-semibold whitespace-nowrap tabular-nums">
              {value}
            </div>
            <div className="text-[13px] leading-[18px] text-muted-foreground">{name}</div>
          </div>
        ))}
      </div>
    </Card>
  );
}

const BAR = 24;

/** The weeks of the plan, each with its sessions as bars as high as they are long. */
export function PreviewCard({ preview, input }: { preview: Preview; input: PlanInput }) {
  const { sessions, weeks, end } = preview;
  const longest = Math.max(...sessions.map(({ distance }) => distance));
  const color = (isCalm: boolean) => (isCalm ? "var(--primary)" : "var(--sport-running)");
  return (
    <Card className="gap-2 rounded-[18px] px-4 py-3.5">
      <div>
        <h3 className="text-[17px] leading-[22px] font-semibold">{input.name}</h3>
        <p className="text-[13px] leading-[18px] text-muted-foreground">
          {t("{{count}} session until {{end}}", {
            count: sessions.length,
            end: weekdayAndDate(end),
          })}
        </p>
      </div>
      {weeks.map((week, i) => (
        <div key={i} className="flex min-h-9 items-center gap-2 text-sm">
          <span className="w-[22px] font-semibold tabular-nums">{i + 1}</span>
          <span className="min-w-0 flex-1 text-[13px] text-muted-foreground">
            {phaseText(week)}
          </span>
          <span className="flex w-24 items-end gap-1" style={{ height: BAR }}>
            {sessions
              .filter((session) => session.week === i)
              .map(({ date, kind, distance }) => (
                <span
                  key={date}
                  title={withLabel(
                    dayTitle(date, input.start),
                    `${t(KIND_LABELS[kind])}, ${plannedKm(distance)} km`,
                  )}
                  className="flex-1 rounded-[3px]"
                  style={{
                    height: Math.max(3, (BAR * distance) / longest),
                    background: color(isEasy(kind)),
                  }}
                />
              ))}
          </span>
          <span className="w-14 text-right font-semibold whitespace-nowrap tabular-nums">
            {plannedKm(week.plannedKm)} km
          </span>
        </div>
      ))}
      <div className="flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted-foreground">
        {[true, false].map((isCalm) => (
          <span key={String(isCalm)} className="flex items-center gap-1.5">
            <span className="size-2.5 rounded-[3px]" style={{ background: color(isCalm) }} />
            {isCalm ? t("easy") : t("Tempo, intervals, race")}
          </span>
        ))}
      </div>
    </Card>
  );
}

function PreviewStep({
  form,
  set,
  onAction,
}: StepProps & { onAction: (field: WarnedField) => void }) {
  const input = planInput(form);
  const { data: baseline, error: baselineError } = useQuery({
    queryKey: ["training", "baseline"],
    queryFn: api.trainingBaseline,
  });
  const { data: preview, error } = useQuery({
    queryKey: ["training", "preview", input],
    queryFn: () => api.previewTrainingPlan(input),
  });
  if (error || baselineError) {
    return <p className="text-sm text-destructive">{String(error ?? baselineError)}</p>;
  }
  if (!preview || !baseline) return <Skeleton className="h-64 w-full" />;
  return (
    <>
      <Warnings preview={preview} input={input} baseline={baseline} onAction={onAction} />
      <BaselineCard baseline={baseline} />
      <PreviewCard preview={preview} input={input} />
      <Card className="rounded-[18px] px-4 py-0.5">
        <SwitchRow
          label={t("Also create as a goal")}
          detail={goalOfPlan(input, preview)}
          isOn={form.createGoal}
          onChange={(createGoal) => set({ createGoal })}
        />
      </Card>
    </>
  );
}

/** What has to be right to leave each step. */
const STEPS: PlanGap[][] = [["distance"], ["start", "weeks"], []];

function Wizard({ onClose }: { onClose: (plan?: TrainingPlan) => void }) {
  const queryClient = useQueryClient();
  const [form, setForm] = useState(() => emptyPlanForm());
  const [step, setStep] = useState(0);
  const [focus, setFocus] = useState<WarnedField | null>(null);
  const isLast = step === STEPS.length - 1;
  const gaps = planGaps(form);
  const go = (next: number, field: WarnedField | null = null) => {
    setFocus(field);
    setStep(next);
  };

  const create = useMutation({
    mutationFn: () => api.createTrainingPlan(planInput(form), form.createGoal),
    onSuccess: (plan) => {
      invalidateTraining(queryClient);
      if (form.createGoal) invalidateGoals(queryClient);
      toast.success(t("Training plan created"));
      onClose(plan);
    },
    onError: (error) => toast.error(t("Could not save: {{error}}", { error: String(error) })),
  });
  const canGoOn = !STEPS[step].some((gap) => gaps.includes(gap)) && !create.isPending;
  const props: StepProps = {
    form,
    gaps,
    focus,
    set: (change) => setForm((current) => ({ ...current, ...change })),
  };

  return (
    <DialogFrame
      open
      onClose={() => onClose()}
      title={t("New training plan")}
      description={t("Step {{step}} of {{steps}}", { step: step + 1, steps: STEPS.length })}
      className="sm:max-w-[500px]"
      onSubmit={() => {
        if (!canGoOn) return;
        if (isLast) create.mutate();
        else go(step + 1);
      }}
      actions={
        <>
          <Button
            type="button"
            variant="outline"
            className={DIALOG_BUTTON}
            disabled={step === 0 || create.isPending}
            onClick={() => go(step - 1)}
          >
            {t("Back")}
          </Button>
          <Button type="submit" className={DIALOG_BUTTON} disabled={!canGoOn}>
            {isLast ? t("Create plan") : t("Next")}
          </Button>
        </>
      }
    >
      <div className="grid gap-4">
        <div aria-hidden className="flex gap-1">
          {STEPS.map((_, i) => (
            <div
              key={i}
              className={cn("h-1 flex-1 rounded-full", i <= step ? "bg-primary" : "bg-border")}
            />
          ))}
        </div>
        {step === 0 && <TargetStep {...props} />}
        {step === 1 && <ScheduleStep {...props} />}
        {step === 2 && (
          <PreviewStep {...props} onAction={(field) => go(field === "weeks" ? 1 : 0, field)} />
        )}
      </div>
    </DialogFrame>
  );
}

/** Makes a new plan in three steps: target, schedule, and a look at the plan. */
export function PlanWizardDialog({
  open,
  onClose,
}: {
  open: boolean;
  onClose: (plan?: TrainingPlan) => void;
}) {
  return open ? <Wizard onClose={onClose} /> : null;
}
