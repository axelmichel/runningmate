import { PanelRight, Search, SlidersHorizontal, X } from "lucide-react";
import { useEffect, useEffectEvent, useRef, useState } from "react";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { PageAction } from "@/components/page";
import { Input } from "@/components/ui/input";
import type { SidePanel } from "@/hooks/use-frame";
import { t } from "@/i18n";

import { FilterChips } from "./filter-chips";
import { FilterDialog } from "./filter-dialog";

/** The search field, what is filtered by, and the buttons of the filter and the details panel. */
export function SearchBar({
  view,
  filter,
  today,
  onFilterChange,
  isSearching,
  onSearched,
  details,
}: {
  view: ViewMode;
  filter: ActivityFilter;
  today: string;
  onFilterChange: (filter: ActivityFilter) => void;
  /** Whether the cursor is to go into the field, which `onSearched` takes back. */
  isSearching: boolean;
  onSearched: () => void;
  details: SidePanel;
}) {
  const [text, setText] = useState(filter.searchText ?? "");
  const [dialogOpen, setDialogOpen] = useState(false);
  const input = useRef<HTMLInputElement>(null);

  const goToField = useEffectEvent(() => {
    input.current?.focus();
    input.current?.select();
    onSearched();
  });
  useEffect(() => {
    if (isSearching) goToField();
  }, [isSearching]);

  // Search as you type, after a short pause.
  useEffect(() => {
    const trimmed = text.trim();
    if (trimmed === (filter.searchText ?? "")) return;
    const timer = setTimeout(
      () => onFilterChange({ ...filter, searchText: trimmed || undefined }),
      250,
    );
    return () => clearTimeout(timer);
  }, [text, filter, onFilterChange]);

  return (
    <div className="flex flex-wrap items-center gap-2.5">
      <div className="relative min-w-60 flex-1">
        <Search className="pointer-events-none absolute top-1/2 left-3.5 size-[18px] -translate-y-1/2 text-muted-foreground" />
        <Input
          ref={input}
          value={text}
          placeholder={t("Title, place or distance, such as 10km or >21")}
          aria-label={t("Search")}
          title={t(
            "Every word has to appear in the title, comment or place. Distances: 10km (about), >21, <5km, 10-15km.",
          )}
          className="h-11 rounded-xl bg-card pr-10 pl-11 text-[15px] md:text-[15px]"
          onChange={(event) => setText(event.target.value)}
          onKeyDown={(event) => event.key === "Escape" && setText("")}
        />
        {text && (
          <button
            type="button"
            title={t("Clear search")}
            aria-label={t("Clear search")}
            className="absolute top-1/2 right-2 flex size-7 -translate-y-1/2 items-center justify-center rounded-full text-muted-foreground outline-none hover:text-foreground focus-visible:ring-3 focus-visible:ring-ring/50"
            onClick={() => setText("")}
          >
            <X className="size-4" />
          </button>
        )}
      </div>
      <FilterChips
        filter={filter}
        today={today}
        onChange={(next) => {
          if (!next.searchText) setText("");
          onFilterChange(next);
        }}
        besideSearch
      />
      <button
        type="button"
        className="flex h-11 items-center gap-2 rounded-xl border bg-card px-4 text-[15px] font-semibold outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={() => setDialogOpen(true)}
      >
        <SlidersHorizontal className="size-[18px]" />
        {t("Filter")}
      </button>
      <PageAction
        label={t("Toggle details panel")}
        icon={PanelRight}
        aria-pressed={details.open}
        onClick={() => details.setOpen(!details.open)}
      />
      <FilterDialog
        open={dialogOpen}
        onOpenChange={setDialogOpen}
        view={view}
        today={today}
        filter={filter}
        onApply={onFilterChange}
      />
    </div>
  );
}
