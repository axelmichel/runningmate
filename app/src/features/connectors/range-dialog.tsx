import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { Button } from "@/components/ui/button";
import { t } from "@/i18n";

import type { RangeInput } from "./range";
import { RangeFields } from "./range-fields";

/** Limits the files that are imported next to a period. */
export function RangeDialog({
  open,
  onClose,
  value,
  onChange,
}: {
  open: boolean;
  onClose: () => void;
  value: RangeInput;
  onChange: (value: RangeInput) => void;
}) {
  return (
    <DialogFrame
      open={open}
      onClose={onClose}
      title={t("Limit the period")}
      className="sm:max-w-[440px]"
      actions={<DoneButton onClick={onClose} />}
    >
      <RangeFields
        id="files"
        value={value}
        onChange={onChange}
        hint={t("Optional: only files with activities in this period are imported. Newest first.")}
      />
    </DialogFrame>
  );
}

/** Closes a dialog whose changes count at once. */
export function DoneButton({ onClick }: { onClick: () => void }) {
  return (
    <Button type="button" className={`${DIALOG_BUTTON} ml-auto`} onClick={onClick}>
      {t("Done")}
    </Button>
  );
}
