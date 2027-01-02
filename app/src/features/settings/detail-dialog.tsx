import { useState } from "react";

import type { Gender } from "@/bindings/Gender";
import type { User } from "@/bindings/User";
import type { ZonesPreview } from "@/bindings/ZonesPreview";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { RadioRows } from "@/components/form-parts";
import { numberFormat } from "@/components/stepper-format";
import { StepperRow } from "@/components/stepper-row";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { dayText } from "@/features/connectors/range";
import { t } from "@/i18n";

import { DETAILS, GENDER_LABELS, detailError, type DetailKey } from "./details";
import { typedDetail, type Details } from "./use-user";
import { isBirthday } from "./validation";

const GENDERS = ["female", "male", "none"] as const;

/** Changes or removes one detail; only what can be right is saved. */
export function DetailDialog({
  detail,
  user,
  preview,
  onClose,
  onSave,
}: {
  detail: DetailKey;
  user: User | null;
  preview: ZonesPreview | undefined;
  onClose: () => void;
  onSave: (change: Partial<Details>) => void;
}) {
  const { label, why, number } = DETAILS[detail];
  // 0 is no value, as earlier versions stored it.
  const [saved] = useState(() => typedDetail(user?.[detail] || null));
  const [text, setText] = useState(saved);
  const errorOf = (value: string) => detailError(detail, value, user, preview?.defaultMax);
  const error = errorOf(text);

  const save = (value: string) => {
    if (errorOf(value)) return setText(value);
    const entered = value.trim();
    if (entered !== saved)
      onSave({ [detail]: entered === "" ? null : number ? Number(entered) : entered });
    onClose();
  };
  const first =
    (detail === "hrMax" && preview?.defaultMax) ||
    (detail === "hrMin" && preview?.defaultMin) ||
    number?.first;

  return (
    <DialogFrame
      open
      onClose={onClose}
      title={t(label)}
      description={t(why)}
      className="sm:max-w-[440px]"
      onSubmit={() => save(text)}
      actions={
        <>
          {/* A sex that isn't specified is a choice of its own. */}
          {saved !== "" && detail !== "gender" && (
            <Button
              type="button"
              variant="outline"
              className={DIALOG_BUTTON}
              onClick={() => save("")}
            >
              {t("Remove")}
            </Button>
          )}
          <Button type="submit" className={`${DIALOG_BUTTON} ml-auto`} disabled={error !== null}>
            {t("Done")}
          </Button>
        </>
      }
    >
      <div className="grid gap-2">
        {number ? (
          <StepperRow
            autoFocus
            name={t(label)}
            value={text === "" ? null : Number(text)}
            step={number.step}
            first={first || undefined}
            unit={t(number.unit)}
            format={numberFormat(number.decimals)}
            onChange={(value) =>
              // Steps of a tenth don't add up exactly.
              setText(typedDetail(value === null ? null : Number(value.toFixed(number.decimals))))
            }
          />
        ) : detail === "gender" ? (
          <Card className="rounded-[18px] px-4 py-0">
            <RadioRows
              label={t(label)}
              options={GENDERS.map((value) => ({ value, label: t(GENDER_LABELS[value]) }))}
              value={(text || "none") as Gender | "none"}
              onChange={(value) => setText(value === "none" ? "" : value)}
            />
          </Card>
        ) : (
          <Input
            autoFocus
            type={detail === "birthday" ? "date" : "text"}
            aria-label={t(label)}
            aria-invalid={error !== null}
            value={text}
            className="h-12 rounded-[14px] bg-card px-3.5 text-base md:text-base"
            onChange={(event) => setText(event.target.value)}
          />
        )}
        {/* The date field follows the system's language, not the app's. */}
        {detail === "birthday" && isBirthday(text) && (
          <p className="text-[13px] text-muted-foreground">{dayText(text)}</p>
        )}
        {error && (
          <p role="alert" className="text-[13px] text-destructive">
            {t(error)}
          </p>
        )}
      </div>
    </DialogFrame>
  );
}
