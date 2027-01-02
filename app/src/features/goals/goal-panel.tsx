import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useEffect, useRef, useState } from "react";
import { toast } from "sonner";

import type { Goal } from "@/bindings/Goal";
import type { GoalMetric } from "@/bindings/GoalMetric";
import { Choices } from "@/components/choice";
import { FormSection, SwitchRow } from "@/components/form-parts";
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
import { Checkbox } from "@/components/ui/checkbox";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { SportChoices } from "@/features/activities/sport-choices";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import {
  MAX_DAYS,
  METRICS,
  allowsPerActivity,
  allowsRepeat,
  allowsSport,
  allowsTimeLimit,
  describeGoal,
  emptyGoalForm,
  goalForm,
  goalGap,
  goalInput,
  goalSpec,
  invalidateGoals,
  spansFor,
  withMetric,
  type GoalForm,
} from "./goal-math";

const FIELD = "h-11 rounded-[13px] bg-card px-3 text-[15px] md:text-[15px]";

/** How a target is entered: how much a click adds, and in how many of what it is stored in. */
const TARGETS: Record<GoalMetric, { step: number; decimals: number; factor: number }> = {
  // A half marathon has 21.0975 km.
  distance: { step: 5, decimals: 4, factor: 1 },
  duration: { step: 1, decimals: 2, factor: 3600 },
  elevation: { step: 100, decimals: 0, factor: 1 },
  count: { step: 1, decimals: 0, factor: 1 },
  steps: { step: 500, decimals: 0, factor: 1 },
};

function Target({
  metric,
  target,
  onChange,
}: {
  metric: GoalMetric;
  target: number | null;
  onChange: (target: number | null) => void;
}) {
  const { step, decimals, factor } = TARGETS[metric];
  const { label, unit } = METRICS.find((known) => known.metric === metric)!;
  return (
    <StepperRow
      name={t(label)}
      value={target === null ? null : target / factor}
      step={step}
      unit={unit}
      format={numberFormat(decimals)}
      onChange={(value) =>
        onChange(value === null ? null : factor === 1 ? value : Math.round(value * factor))
      }
    />
  );
}

/** Whether it repeats, and from when to when. */
function When({ form, set }: { form: GoalForm; set: (change: Partial<GoalForm>) => void }) {
  const isCalendar = form.span === "week" || form.span === "month" || form.span === "year";
  return (
    <Card className="gap-0 divide-y rounded-[18px] px-4 py-0.5">
      {allowsRepeat(form) && (
        <SwitchRow
          label={t("Repeat")}
          detail={t("Starts over in every period")}
          isOn={form.repeat}
          onChange={(repeat) => set({ repeat })}
        />
      )}
      <div className="grid gap-1.5 py-3">
        <div className="flex items-center justify-between gap-3">
          <Label htmlFor="goal-start" className="text-base font-medium">
            {t("Start")}
          </Label>
          <Input
            id="goal-start"
            type="date"
            value={form.start}
            className={`${FIELD} w-40`}
            onChange={(event) => set({ start: event.target.value })}
          />
        </div>
        {isCalendar && (
          <p className="text-[13px] leading-[18px] text-muted-foreground">
            {t("The period holding this day counts in full")}
          </p>
        )}
      </div>
      <div className="grid gap-2 py-3">
        <div className="flex min-h-11 items-center justify-between gap-3">
          <Label htmlFor="goal-end" className="text-base font-medium">
            {t("End")}
          </Label>
          {form.end !== null && (
            <Input
              id="goal-end"
              type="date"
              value={form.end}
              className={`${FIELD} w-40`}
              onChange={(event) => set({ end: event.target.value })}
            />
          )}
        </div>
        {/* A date field can't be emptied once set, so "no end" is a choice of its own. */}
        <Label htmlFor="goal-endless" className="font-normal">
          <Checkbox
            id="goal-endless"
            checked={form.end === null}
            onCheckedChange={(checked) => set({ end: checked === true ? null : form.start })}
          />
          {t("No end date")}
        </Label>
      </div>
    </Card>
  );
}

function GoalFields({ goal, onDone }: { goal: Goal | null; onDone: () => void }) {
  const queryClient = useQueryClient();
  const [form, setForm] = useState<GoalForm>(() => (goal ? goalForm(goal) : emptyGoalForm()));
  const [isDeleting, setDeleting] = useState(false);
  const top = useRef<HTMLDivElement>(null);
  // The card clicked may be further down than the panel.
  useEffect(() => {
    if (goal) top.current?.scrollIntoView({ block: "nearest" });
  }, [goal]);
  const set = (change: Partial<GoalForm>) => setForm((current) => ({ ...current, ...change }));
  const gap = goalGap(form);
  const words = gap === null ? describeGoal(goalSpec(form)) : null;

  const done = () => {
    invalidateGoals(queryClient);
    onDone();
  };
  const onError = (error: unknown) =>
    toast.error(t("Could not save: {{error}}", { error: String(error) }));
  const save = useMutation({
    mutationFn: () =>
      goal ? api.updateGoal(goal.id, goalInput(form)) : api.createGoal(goalInput(form)),
    onSuccess: () => {
      toast.success(t("Goal saved"));
      done();
    },
    onError,
  });
  const archive = useMutation({
    mutationFn: () => api.archiveGoal(goal!.id, !goal!.archived),
    onSuccess: done,
    onError,
  });
  const remove = useMutation({
    mutationFn: () => api.deleteGoal(goal!.id),
    onSuccess: () => {
      toast.success(t("Goal deleted"));
      done();
    },
    onError: (error) => toast.error(t("Could not delete: {{error}}", { error: String(error) })),
  });
  const isPending = save.isPending || archive.isPending || remove.isPending;

  return (
    <form
      className="grid min-w-0 gap-3.5"
      onSubmit={(event) => {
        event.preventDefault();
        if (gap === null && !isPending) save.mutate();
      }}
    >
      <div
        ref={top}
        aria-live="polite"
        className="scroll-mt-20 rounded-[18px] bg-primary p-4 text-primary-foreground"
      >
        <p data-private={form.name.trim() !== ""} className="truncate text-[13px] leading-[18px]">
          {form.name.trim() || t("Your goal")}
        </p>
        <p className="mt-0.5 text-xl leading-[26px] font-semibold">{words ?? t(gap!)}</p>
      </div>
      <FormSection title={t("Goal for")}>
        <Choices
          label={t("Goal for")}
          options={METRICS.map(({ metric, label }) => ({ value: metric, label: t(label) }))}
          value={form.metric}
          onChange={(metric) => setForm((current) => withMetric(current, metric))}
        />
      </FormSection>
      {allowsSport(form) && (
        <FormSection title={t("Sport")}>
          <SportChoices value={form.view} onChange={(view) => set({ view })} />
        </FormSection>
      )}
      {form.metric && (
        <>
          <FormSection title={t("Target")}>
            <Target
              // What is typed for one kind doesn't stay in the field of the next.
              key={form.metric}
              metric={form.metric}
              target={form.target}
              onChange={(target) => set({ target })}
            />
          </FormSection>
          {allowsPerActivity(form) && (
            <FormSection title={t("Counted")}>
              <Choices
                label={t("Counted")}
                options={[
                  { value: "total", label: t("All together") },
                  { value: "activity", label: t("In one activity") },
                ]}
                value={form.perActivity ? "activity" : "total"}
                onChange={(counted) => set({ perActivity: counted === "activity" })}
              />
            </FormSection>
          )}
          {allowsTimeLimit(form) && (
            <StepperRow
              name={t("Time limit")}
              detail={t("Optional")}
              value={form.maxDuration}
              step={60}
              empty={t("none")}
              format={TIME_FORMAT}
              onChange={(maxDuration) => set({ maxDuration })}
            />
          )}
          <FormSection title={t("Period")}>
            <Choices
              label={t("Period")}
              options={spansFor(form.metric).map(({ span, label }) => ({
                value: span,
                label: t(label),
              }))}
              value={form.span}
              onChange={(span) => set({ span })}
            />
          </FormSection>
        </>
      )}
      {form.span === "days" && (
        <StepperRow
          name={t("Number of days")}
          value={form.days}
          step={1}
          most={MAX_DAYS}
          format={numberFormat()}
          onChange={(days) => set({ days })}
        />
      )}
      {form.span && (
        <>
          <When form={form} set={set} />
          <Label htmlFor="goal-name" className="grid gap-2 text-[15px] leading-5 font-semibold">
            {t("Name")}
            <Input
              id="goal-name"
              value={form.name}
              placeholder={words ?? undefined}
              className={`${FIELD} font-normal`}
              onChange={(event) => set({ name: event.target.value })}
            />
          </Label>
        </>
      )}
      <Button type="submit" size="xl" className="h-13" disabled={gap !== null || isPending}>
        {goal ? t("Save") : t("Create goal")}
      </Button>
      {goal && (
        <>
          <div className="grid grid-cols-2 gap-2">
            <Button type="button" size="xl" variant="outline" onClick={onDone}>
              {t("Cancel")}
            </Button>
            <Button
              type="button"
              size="xl"
              variant="outline"
              disabled={isPending}
              onClick={() => archive.mutate()}
            >
              {goal.archived ? t("Restore") : t("Archive")}
            </Button>
          </div>
          <Button
            type="button"
            size="xl"
            variant="ghost"
            className="text-(--new-label)"
            disabled={isPending}
            onClick={() => setDeleting(true)}
          >
            {t("Delete goal")}
          </Button>
          <AlertDialog open={isDeleting} onOpenChange={setDeleting}>
            <AlertDialogContent>
              <AlertDialogHeader>
                <AlertDialogTitle>{t("Delete this goal?")}</AlertDialogTitle>
                <AlertDialogDescription>
                  {t(
                    "The goal and the stars it gave are removed; the activities stay as they are. Archive it instead to keep them.",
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
        </>
      )}
    </form>
  );
}

/** Makes a goal, or changes, archives or deletes `goal`. What it asks for stands at the top. */
export function GoalPanel({ goal, onDone }: { goal: Goal | null; onDone: () => void }) {
  // Counted, so the form is empty again after each new goal.
  const [made, setMade] = useState(0);
  return (
    <section className="grid min-w-0 gap-3.5 rounded-[18px] border bg-page p-4">
      <h2 className="text-[17px] leading-6 font-semibold">
        {goal ? t("Edit goal") : t("New goal")}
      </h2>
      <GoalFields
        key={goal?.id ?? `new-${made}`}
        goal={goal}
        onDone={() => {
          setMade((count) => count + 1);
          onDone();
        }}
      />
    </section>
  );
}
