import { useQuery } from "@tanstack/react-query";
import { listen } from "@tauri-apps/api/event";
import { RefreshCw } from "lucide-react";
import {
  useCallback,
  useEffect,
  useEffectEvent,
  useMemo,
  useRef,
  useState,
  type CSSProperties,
} from "react";
import { useTranslation } from "react-i18next";

import { AppSidebar } from "@/components/app-sidebar";
import { BackSlotContext } from "@/components/back-slot";
import { pageTitle, type Destination, type Page } from "@/components/navigation";
import { PageAction, PageHeader } from "@/components/page";
import { HeadSlotContext } from "@/components/head-slot";
import { SidebarInset, SidebarProvider } from "@/components/ui/sidebar";
import { AboutDialog } from "@/features/about-dialog";
import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/features/activities/view-mode";
import { CalendarPage } from "@/features/calendar/calendar-page";
import { THIS_MONTH, type Shown } from "@/features/calendar/period";
import { ConnectionsPage } from "@/features/connectors/connections-page";
import { SyncOnOpen } from "@/features/connectors/sync-on-open";
import { useSyncState } from "@/features/connectors/sync-state";
import { OpenCompareContext } from "@/features/compare/compare-context";
import { parseSelection, type CompareSelection } from "@/features/compare/compare-math";
import { ComparePage } from "@/features/compare/compare-page";
import { DailyValuesPage } from "@/features/daily-values/daily-values-page";
import { useDailyValuesInfo } from "@/features/daily-values/use-daily-values";
import { sourceText } from "@/features/daily-values/value-texts";
import { ActivitySlotContext } from "@/features/detail/activity-slot";
import { useGuard } from "@/features/detail/use-unsaved-guard";
import { GalleryPage } from "@/features/gallery/gallery-page";
import { GoalsPage } from "@/features/goals/goals-page";
import { HealthPage } from "@/features/health/health-page";
import { ImportRunsProvider } from "@/features/import/import-runs-provider";
import { RouteHeatmapPage } from "@/features/route-heatmap/route-heatmap-page";
import { SegmentsPage } from "@/features/segments/segments-page";
import { useSegments } from "@/features/segments/use-segments";
import { SettingsPage } from "@/features/settings/settings-page";
import { TrainingPage } from "@/features/training/training-page";
import { useBackendEvents } from "@/hooks/use-backend-events";
import { ColumnsContext, useFrame } from "@/hooks/use-frame";
import { useNow } from "@/hooks/use-now";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";
import { SIDEBAR_WIDTH, SIDEBAR_WIDTH_COLLAPSED } from "@/lib/frame";
import { cn } from "@/lib/utils";

const COMPARE_STORAGE_KEY = "runningmate-compare";

/** What stands below the title of a page, where nothing of its own does. */
const SUBTITLES: Partial<Record<Page, string>> = {
  heatmap: tk("All tracks on one map. The stronger the line, the more often you were there."),
  gallery: tk("Photos and videos of your activities"),
  compare: tk("Up to ten activities side by side"),
};

const SIDEBAR_SIZES = {
  "--sidebar-width": `${SIDEBAR_WIDTH}px`,
  "--sidebar-width-icon": `${SIDEBAR_WIDTH_COLLAPSED}px`,
} as CSSProperties;

function App() {
  const [viewMode, setViewMode] = useState<ViewMode>("All");
  const [page, setPage] = useState<Page>("calendar");
  // Lives here so another page doesn't take it back to today.
  const [shown, setShown] = useState<Shown>(THIS_MONTH);
  const [isList, setList] = useState(false);
  const [filter, setFilter] = useState<ActivityFilter>({});
  // Until the cursor is in the search field.
  const [isSearching, setSearching] = useState(false);
  const [aboutOpen, setAboutOpen] = useState(false);
  // Lives here so the segment window can open the Compare page with its passes.
  const [comparison, setComparison] = useState<CompareSelection>(() =>
    parseSelection(localStorage.getItem(COMPARE_STORAGE_KEY)),
  );
  // The open activity lies over the page it was opened from.
  const [slot, setSlot] = useState<HTMLElement | null>(null);
  const [headSlot, setHeadSlot] = useState<HTMLElement | null>(null);
  const closeActivity = useRef<(() => void) | null>(null);
  const onOpened = useCallback((close: (() => void) | null) => {
    closeActivity.current = close;
  }, []);
  // What leads the page back to the current day, week or month, while it shows another one.
  const back = useRef<(() => void) | null>(null);
  const activitySlot = useMemo(() => ({ element: slot, onOpened }), [slot, onOpened]);
  const guard = useGuard();
  useBackendEvents();
  // Re-renders the whole app when the language changes (see src/i18n).
  useTranslation();
  const frame = useFrame();
  const sync = useSyncState();
  const dailyValues = sourceText(useDailyValuesInfo().data, useNow(30_000));
  const { data: info } = useQuery({ queryKey: ["appInfo"], queryFn: api.appInfo });

  const changeComparison = (next: CompareSelection) => {
    localStorage.setItem(COMPARE_STORAGE_KEY, JSON.stringify(next));
    setComparison(next);
  };
  /** Goes to a page, and away from the open activity; with unsaved edits there it asks first. */
  const goTo = (next: Page, before?: () => void) =>
    guard(() => {
      closeActivity.current?.();
      before?.();
      setPage(next);
    });
  const openComparison = (next: CompareSelection) => goTo("compare", () => changeComparison(next));

  /** The one way everything opens, from the sidebar, the menu and its shortcuts. */
  const open = (destination: Destination) => {
    switch (destination) {
      case "search":
        return goTo("calendar", () => {
          setSearching(true);
          setList(true);
        });
      case "calendar":
        // Back to the period shown last.
        return goTo(destination, () => setList(false));
      case "user":
        return goTo("settings");
      case "about":
        return setAboutOpen(true);
      case "current-period":
        // Below an open activity it would change the page unseen.
        return closeActivity.current ? undefined : back.current?.();
      default:
        return goTo(destination);
    }
  };

  // Native menu items (src-tauri/src/menu.rs) arrive as `menu` events.
  const onMenu = useEffectEvent(open);
  useEffect(() => {
    const unlisten = listen<Destination>("menu", ({ payload }) => onMenu(payload));
    return () => {
      unlisten.then((stop) => stop());
    };
  }, []);

  const { data: segments } = useSegments("All", "", page === "segments");
  const isStart = page === "calendar";
  const isDaily = page === "daily-values";
  const subtitle = isDaily
    ? (dailyValues ?? sync?.text)
    : isStart && sync?.hasSynced
      ? sync.text
      : (page === "goals" || page === "training") && sync?.hasSynced
        ? sync.hasFailed
          ? sync.text
          : t("Synced with your iPhone")
        : page === "segments"
          ? segments &&
            t("{{count}} segment · mark new ones on the map of an activity", {
              count: segments.length,
            })
          : page === "health"
            ? t("Fitness, form and heart rate from your activities")
            : page === "sync"
              ? sync?.text
              : page === "settings"
                ? [
                    t("All details are optional"),
                    ...(sync?.isPaired ? [t("synced with your iPhone, if allowed there")] : []),
                  ].join(" · ")
                : SUBTITLES[page] && t(SUBTITLES[page]);

  return (
    <ImportRunsProvider>
      <SyncOnOpen />
      <OpenCompareContext.Provider value={openComparison}>
        <SidebarProvider
          open={frame.sidebar.open}
          onOpenChange={frame.sidebar.setOpen}
          style={SIDEBAR_SIZES}
          // Over the content it leaves the room of the collapsed one beside it.
          className={cn(
            frame.sidebar.floats && "[&_[data-slot=sidebar-gap]]:w-(--sidebar-width-icon)",
          )}
        >
          <AppSidebar
            page={page}
            onOpen={open}
            sync={sync}
            onSync={() => open("sync")}
            panel={frame.sidebar}
          />
          {/* Isolated, so maps with their high layers stay below the sidebar. */}
          <SidebarInset className="group/inset isolate h-svh min-w-0 overflow-hidden bg-page">
            {/* Kept below an open activity, but unseen: WebKit paints maps above what lies over them. */}
            <div className="flex min-h-0 flex-1 flex-col group-has-data-[slot=activity-page]/inset:invisible">
              <PageHeader title={t(pageTitle(page))} subtitle={subtitle}>
                {(isStart || (isDaily && dailyValues)) && (
                  <PageAction
                    label={t("Connections")}
                    icon={RefreshCw}
                    onClick={() => open("sync")}
                  />
                )}
                <div ref={setHeadSlot} className="contents" />
              </PageHeader>
              <div className="min-h-0 flex-1">
                <BackSlotContext value={back}>
                  <HeadSlotContext value={headSlot}>
                    <ActivitySlotContext value={activitySlot}>
                      <ColumnsContext value={frame.columns}>
                        {page === "calendar" ? (
                          <CalendarPage
                            shown={shown}
                            onShownChange={setShown}
                            isList={isList}
                            onListChange={setList}
                            view={viewMode}
                            onViewChange={setViewMode}
                            filter={filter}
                            onFilterChange={setFilter}
                            isSearching={isSearching}
                            onSearched={() => setSearching(false)}
                            details={frame.details}
                            dataDir={info?.dataDir}
                            onHealth={() => setPage("health")}
                            onGoals={() => setPage("goals")}
                            onTraining={() => setPage("training")}
                          />
                        ) : page === "daily-values" ? (
                          <DailyValuesPage
                            isPaired={sync?.isPaired}
                            onConnect={() => open("sync")}
                            onGoals={() => setPage("goals")}
                          />
                        ) : page === "health" ? (
                          <HealthPage />
                        ) : page === "segments" ? (
                          <SegmentsPage dataDir={info?.dataDir} />
                        ) : page === "goals" ? (
                          <GoalsPage dataDir={info?.dataDir} />
                        ) : page === "training" ? (
                          <TrainingPage dataDir={info?.dataDir} />
                        ) : page === "heatmap" ? (
                          <RouteHeatmapPage />
                        ) : page === "gallery" ? (
                          <GalleryPage dataDir={info?.dataDir} />
                        ) : page === "sync" ? (
                          <ConnectionsPage />
                        ) : page === "settings" ? (
                          <SettingsPage />
                        ) : (
                          <ComparePage
                            selection={comparison}
                            onSelectionChange={changeComparison}
                            dataDir={info?.dataDir}
                          />
                        )}
                      </ColumnsContext>
                    </ActivitySlotContext>
                  </HeadSlotContext>
                </BackSlotContext>
              </div>
            </div>
            <div ref={setSlot} />
          </SidebarInset>
          <AboutDialog open={aboutOpen} onOpenChange={setAboutOpen} />
        </SidebarProvider>
      </OpenCompareContext.Provider>
    </ImportRunsProvider>
  );
}

export default App;
