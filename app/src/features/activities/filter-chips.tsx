import { X } from "lucide-react";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import { Button } from "@/components/ui/button";
import { t } from "@/i18n";

import { filterChips } from "./filters";

/** The parts of the filter that are set, each to be taken out with a click, or all at once. */
export function FilterChips({
  filter,
  today,
  onChange,
  besideSearch = false,
}: {
  filter: ActivityFilter;
  today: string;
  onChange: (filter: ActivityFilter) => void;
  /** Whether the search field beside them shows the text searched for. */
  besideSearch?: boolean;
}) {
  const chips = filterChips(filter, today);
  return (
    <>
      {chips
        .filter(({ key }) => !besideSearch || key !== "searchText")
        .map(({ key, label, rest }) => (
          <button
            key={key}
            type="button"
            title={t("Remove this filter")}
            className="flex h-11 max-w-full items-center gap-1.5 rounded-xl border border-primary bg-card px-3.5 text-sm font-medium text-primary outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50"
            onClick={() => onChange(rest)}
          >
            <span data-private className="truncate">
              {label}
            </span>
            <X className="size-3.5 shrink-0" />
          </button>
        ))}
      {chips.length > 1 && (
        <Button variant="ghost" className="h-11 rounded-xl" onClick={() => onChange({})}>
          {t("Reset")}
        </Button>
      )}
    </>
  );
}
