import { useState, type ReactNode } from "react";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { t } from "@/i18n";

import { draftToFilter, toDraft, type Draft } from "./filters";

type FilterDialogProps = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  filter: ActivityFilter;
  onApply: (filter: ActivityFilter) => void;
};

export function FilterDialog(props: FilterDialogProps) {
  // Mounted while open, so the form restarts from the current filter each time.
  return props.open && <FilterForm {...props} />;
}

function FilterForm({ open, onOpenChange, filter, onApply }: FilterDialogProps) {
  const close = () => onOpenChange(false);
  const [draft, setDraft] = useState<Draft>(() => toDraft(filter));
  const field = (key: keyof Draft, type: "date" | "number") => (
    <Input
      id={key}
      type={type}
      min={type === "number" ? 0 : undefined}
      step="any"
      value={draft[key]}
      onChange={(event) => setDraft({ ...draft, [key]: event.target.value })}
    />
  );
  const row = (label: string, unit: string, min: ReactNode, max: ReactNode, id: keyof Draft) => (
    <div className="grid grid-cols-[7rem_1fr_1fr] items-center gap-2">
      <Label htmlFor={id}>
        {label}
        {unit && <span className="text-muted-foreground"> ({unit})</span>}
      </Label>
      {min}
      {max}
    </div>
  );

  return (
    <DialogFrame
      open={open}
      onClose={close}
      title={t("Filter activities")}
      description={t("Leave a field empty to not filter by it.")}
      onSubmit={() => {
        onApply(draftToFilter(draft, filter.searchText));
        close();
      }}
      actions={
        <>
          <Button type="button" variant="outline" className={DIALOG_BUTTON} onClick={close}>
            {t("Cancel")}
          </Button>
          <Button type="submit" className={DIALOG_BUTTON}>
            {t("Apply")}
          </Button>
        </>
      }
    >
      <div className="grid gap-3">
        <div className="grid grid-cols-[7rem_1fr_1fr] gap-2 text-xs text-muted-foreground">
          <span />
          <span>{t("From")}</span>
          <span>{t("To")}</span>
        </div>
        {row(t("Date"), "", field("minDate", "date"), field("maxDate", "date"), "minDate")}
        {row(
          t("Distance"),
          "km",
          field("minDistance", "number"),
          field("maxDistance", "number"),
          "minDistance",
        )}
        {row(
          t("Duration"),
          "min",
          field("minDuration", "number"),
          field("maxDuration", "number"),
          "minDuration",
        )}
        {row(
          t("Elevation"),
          "m",
          field("minElevation", "number"),
          field("maxElevation", "number"),
          "minElevation",
        )}
      </div>
    </DialogFrame>
  );
}
