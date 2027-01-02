import { useState } from "react";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { t } from "@/i18n";

import { DIALOG_BUTTON, DialogFrame } from "./dialog-frame";

/** Another name for something that has `name`; an empty one can't be saved. */
export function RenameDialog({
  title,
  name,
  isPending,
  onClose,
  onSave,
}: {
  title: string;
  name: string;
  isPending: boolean;
  onClose: () => void;
  onSave: (name: string) => void;
}) {
  const [value, setValue] = useState(name);
  const canSave = value.trim() !== "" && !isPending;
  return (
    <DialogFrame
      open
      onClose={onClose}
      title={title}
      className="sm:max-w-[440px]"
      onSubmit={() => canSave && onSave(value.trim())}
      actions={
        <>
          <Button type="button" variant="outline" className={DIALOG_BUTTON} onClick={onClose}>
            {t("Cancel")}
          </Button>
          <Button type="submit" className={DIALOG_BUTTON} disabled={!canSave}>
            {t("Save")}
          </Button>
        </>
      }
    >
      <Input
        autoFocus
        aria-label={t("Name")}
        value={value}
        className="h-11 rounded-[13px] bg-card px-3"
        onChange={(event) => setValue(event.target.value)}
      />
    </DialogFrame>
  );
}
