import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { Choices, Switch } from "@/components/choice";
import { ActivityList } from "@/features/activities/activity-list";
import { FilterChips } from "@/features/activities/filter-chips";
import { VIEW_MODES, sportName } from "@/features/activities/view-mode";
import { localDay } from "@/features/dashboard/dashboard";
import { useToday } from "@/features/dashboard/use-today";
import { useColumns, type SidePanel } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { viewedAs, type PeriodKind, type Shown } from "./period";
import { PeriodView } from "./period-view";
import { YearView } from "./year-view";

/**
 * The start page: the activities of a day, a week, a month or a year, or all of them as a list. The
 * sport and the filter apply to every view.
 */
export function CalendarPage({
  shown,
  onShownChange,
  isList,
  onListChange,
  view,
  onViewChange,
  filter,
  onFilterChange,
  isSearching,
  onSearched,
  details,
  dataDir,
  onHealth,
  onGoals,
  onTraining,
}: {
  /** The period, which the list leaves as it is. */
  shown: Shown;
  onShownChange: (shown: Shown) => void;
  isList: boolean;
  onListChange: (isList: boolean) => void;
  view: ViewMode;
  onViewChange: (view: ViewMode) => void;
  /** Set in the list. */
  filter: ActivityFilter;
  onFilterChange: (filter: ActivityFilter) => void;
  /** Whether the cursor is to go into the search field of the list. */
  isSearching: boolean;
  onSearched: () => void;
  /** The details panel of the list. */
  details: SidePanel;
  dataDir?: string;
  onHealth: () => void;
  onGoals: () => void;
  onTraining: () => void;
}) {
  const today = localDay(useToday());
  const three = useColumns() === 3;
  const toolbar = (
    <>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <Switch<PeriodKind | "list">
          label={t("View")}
          options={[
            { value: "day", label: t("Day") },
            { value: "week", label: t("Week") },
            { value: "month", label: t("Month") },
            { value: "year", label: t("Year") },
            { value: "list", label: t("List") },
          ]}
          value={isList ? "list" : shown.kind}
          onChange={(next) => {
            onListChange(next === "list");
            if (next !== "list") onShownChange(viewedAs(shown, next));
          }}
          className={cn(!three && "auto-cols-[minmax(5rem,1fr)]")}
        />
        <Choices
          label={t("Sport")}
          options={VIEW_MODES.map(({ mode }) => ({ value: mode, label: sportName(mode) }))}
          value={view}
          onChange={onViewChange}
        />
      </div>
      {/* The list has them beside its search field. */}
      {!isList && Object.keys(filter).length > 0 && (
        <div className="flex flex-wrap items-center gap-2.5">
          <FilterChips filter={filter} today={today} onChange={onFilterChange} />
        </div>
      )}
    </>
  );
  const shared = { toolbar, view, filter, dataDir };

  if (isList)
    return (
      <ActivityList
        {...shared}
        onFilterChange={onFilterChange}
        isSearching={isSearching}
        onSearched={onSearched}
        details={details}
      />
    );
  const period = { ...shared, shown, onShownChange, onHealth };
  return shown.kind === "year" ? (
    <YearView {...period} />
  ) : (
    <PeriodView {...period} onGoals={onGoals} onTraining={onTraining} />
  );
}
