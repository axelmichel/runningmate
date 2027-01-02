import { useState } from "react";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { Choices } from "@/components/choice";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { t } from "@/i18n";

import { draftToFilter, quickPeriods, toDraft, type Draft } from "./filters";
import { useSummary } from "./use-summary";

type FilterDialogProps = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** The sport shown, for the number of hits. */
  view: ViewMode;
  today: string;
  filter: ActivityFilter;
  onApply: (filter: ActivityFilter) => void;
};

export function FilterDialog(props: FilterDialogProps) {
  // Mounted while open, so the form restarts from the current filter each time.
  return props.open && <FilterForm {...props} />;
}

function FilterForm({ open, onOpenChange, view, today, filter, onApply }: FilterDialogProps) {
  const close = () => onOpenChange(false);
  const [draft, setDraft] = useState<Draft>(() => toDraft(filter));
  const chosen = draftToFilter(draft, filter.searchText);
  const count = useSummary(view, chosen)?.count;
  const periods = quickPeriods(today);
  const period = periods.find(
    ({ days }) => days.first === draft.minDate && days.last === draft.maxDate,
  );

  const field = (key: keyof Draft, name: string) => (
    <Input
      id={key}
      type={key.endsWith("Date") ? "date" : "number"}
      min={key.endsWith("Date") ? undefined : 0}
      step="any"
      aria-label={name}
      placeholder={key.startsWith("min") ? t("from") : t("to")}
      className="h-11 rounded-xl bg-card px-3 text-[15px] md:text-[15px]"
      value={draft[key]}
      onChange={(event) => setDraft({ ...draft, [key]: event.target.value })}
    />
  );
  const row = (label: string, unit: string | null, min: keyof Draft, max: keyof Draft) => (
    <div className="grid grid-cols-[130px_1fr_1fr] items-center gap-2.5">
      <Label htmlFor={min} className="grid gap-0 text-[15px] leading-5 font-medium">
        {label}
        {unit && (
          <span className="text-[13px] leading-4 font-normal text-muted-foreground">{unit}</span>
        )}
      </Label>
      {field(min, `${label}, ${t("from")}`)}
      {field(max, `${label}, ${t("to")}`)}
    </div>
  );

  return (
    <DialogFrame
      open={open}
      onClose={close}
      title={t("Filter activities")}
      onSubmit={() => {
        onApply(chosen);
        close();
      }}
      actions={
        <>
          <Button
            type="button"
            variant="outline"
            className={DIALOG_BUTTON}
            onClick={() => setDraft(toDraft({}))}
          >
            {t("Reset")}
          </Button>
          <Button type="submit" className={DIALOG_BUTTON}>
            {count === undefined ? t("Show activities") : t("Show {{count}} activities", { count })}
          </Button>
        </>
      }
    >
      <div className="grid gap-4">
        <Choices
          label={t("Period")}
          options={periods.map((option) => ({ value: option.period, label: option.label }))}
          value={period?.period ?? null}
          onChange={(value) => {
            const { days } = periods.find((option) => option.period === value)!;
            setDraft({ ...draft, minDate: days.first, maxDate: days.last });
          }}
        />
        <Card className="gap-3 rounded-[16px] p-4">
          {row(t("Date"), null, "minDate", "maxDate")}
          {row(t("Distance"), "km", "minDistance", "maxDistance")}
          {row(t("Duration"), t("Minutes"), "minDuration", "maxDuration")}
          {row(t("Elevation"), "m", "minElevation", "maxElevation")}
        </Card>
        <p className="text-[13px] leading-[18px] text-muted-foreground">
          {t("Empty fields don't filter. Both limits are included.")}
        </p>
      </div>
    </DialogFrame>
  );
}
