import { Choices } from "@/components/choice";
import { t } from "@/i18n";

import { VIEW_MODES, type ViewMode } from "./view-mode";

/** All activities or those of one sport. */
export function SportChoices({
  value,
  onChange,
}: {
  value: ViewMode;
  onChange: (view: ViewMode) => void;
}) {
  return (
    <Choices
      label={t("Sport")}
      options={VIEW_MODES.map(({ mode, label }) => ({ value: mode, label: t(label) }))}
      value={value}
      onChange={onChange}
    />
  );
}
