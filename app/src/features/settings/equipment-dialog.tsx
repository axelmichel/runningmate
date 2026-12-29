import { useState } from "react";

import type { Equipment } from "@/bindings/Equipment";
import type { EquipmentKind } from "@/bindings/EquipmentKind";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { SwitchRow } from "@/components/form-parts";
import { numberFormat } from "@/components/stepper-format";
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
import { t } from "@/i18n";

import { equipmentInput, type EquipmentInput } from "./equipment-input";

/** Adds a shoe or bike, or changes or deletes `item`. */
export function EquipmentDialog({
  kind,
  item,
  onClose,
  onSave,
  onDelete,
}: {
  kind: EquipmentKind;
  item: Equipment | null;
  onClose: () => void;
  onSave: (input: EquipmentInput) => void;
  onDelete: (id: number) => void;
}) {
  const [name, setName] = useState(item?.name ?? "");
  const [weight, setWeight] = useState(item?.weight || null);
  const [inUse, setInUse] = useState(item?.inUse ?? true);
  const [isDeleting, setDeleting] = useState(false);
  const input = equipmentInput({ name, weight, inUse });
  // Separate texts per kind, since German nouns differ in gender and plural.
  const isBike = kind === "bike";

  return (
    <DialogFrame
      open
      onClose={onClose}
      title={item ? item.name : isBike ? t("New bike") : t("New shoe")}
      className="sm:max-w-[440px]"
      onSubmit={() => {
        if (!input) return;
        onSave(input);
        onClose();
      }}
      actions={
        <>
          {item && (
            <Button
              type="button"
              variant="outline"
              className={`${DIALOG_BUTTON} text-destructive`}
              onClick={() => setDeleting(true)}
            >
              {t("Delete…")}
            </Button>
          )}
          <Button type="submit" className={`${DIALOG_BUTTON} ml-auto`} disabled={!input}>
            {t("Done")}
          </Button>
        </>
      }
    >
      <div className="grid gap-3">
        <Input
          autoFocus
          aria-label={t("Name")}
          placeholder={t("Name")}
          value={name}
          className="h-12 rounded-[14px] bg-card px-3.5 text-base md:text-base"
          onChange={(event) => setName(event.target.value)}
        />
        {isBike && (
          <StepperRow
            name={t("Weight")}
            detail={t("Optional")}
            value={weight}
            step={0.1}
            first={8}
            most={49.9}
            unit="kg"
            format={numberFormat(1)}
            onChange={(value) => setWeight(value === null ? null : Number(value.toFixed(1)))}
          />
        )}
        {isBike && !input && name.trim() !== "" && (
          <p role="alert" className="text-[13px] text-destructive">
            {t("Weight in kg, above 0 and below 50.")}
          </p>
        )}
        <Card className="rounded-[18px] px-4 py-0.5">
          <SwitchRow
            label={t("In use")}
            detail={
              inUse
                ? t("Offered for new activities")
                : t("Keeps its distance, but isn't offered for new activities")
            }
            isOn={inUse}
            onChange={setInUse}
          />
        </Card>
      </div>
      <AlertDialog open={isDeleting} onOpenChange={setDeleting}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t("Delete “{{name}}”?", { name: item?.name })}</AlertDialogTitle>
            <AlertDialogDescription>
              {isBike
                ? t(
                    "Activities using it will no longer have a bike assigned. To keep the history, mark it as not in use instead.",
                  )
                : t(
                    "Activities using them will no longer have shoes assigned. To keep the history, mark them as not in use instead.",
                  )}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>{t("Cancel")}</AlertDialogCancel>
            <AlertDialogAction
              variant="destructive"
              onClick={() => {
                if (item) onDelete(item.id);
                onClose();
              }}
            >
              {t("Delete")}
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </DialogFrame>
  );
}
