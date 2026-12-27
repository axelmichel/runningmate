import { useQuery, useQueryClient } from "@tanstack/react-query";
import { listen } from "@tauri-apps/api/event";
import { PanelRight, RefreshCw } from "lucide-react";
import { useEffect, useEffectEvent, useState, type CSSProperties } from "react";
import { useTranslation } from "react-i18next";

import { AppSidebar } from "@/components/app-sidebar";
import { pageTitle, type Destination, type Page } from "@/components/navigation";
import { PageAction, PageHeader } from "@/components/page";
import { SidebarInset, SidebarProvider } from "@/components/ui/sidebar";
import { AboutDialog } from "@/features/about-dialog";
import { ActivitiesPage } from "@/features/activities/activities-page";
import { VIEW_MODES, type ViewMode } from "@/features/activities/view-mode";
import { CalendarPage } from "@/features/calendar/calendar-page";
import { THIS_MONTH, type Shown } from "@/features/calendar/period";
import { lastConnector, type Connector } from "@/features/connectors/connector";
import { ConnectorsDialog } from "@/features/connectors/connectors-dialog";
import { useSyncState } from "@/features/connectors/sync-state";
import { OpenCompareContext } from "@/features/compare/compare-context";
import { parseSelection, type CompareSelection } from "@/features/compare/compare-math";
import { ComparePage } from "@/features/compare/compare-page";
import { DailyValuesPage } from "@/features/daily-values/daily-values-page";
import { DashboardPage } from "@/features/dashboard/dashboard-page";
import { GalleryPage } from "@/features/gallery/gallery-page";
import { GoalsPage } from "@/features/goals/goals-page";
import { HealthPage } from "@/features/health/health-page";
import { RouteHeatmapPage } from "@/features/route-heatmap/route-heatmap-page";
import { invalidateSegments } from "@/features/segments/segment-math";
import { SegmentsPage } from "@/features/segments/segments-page";
import { SystemSettingsDialog } from "@/features/settings/system-settings-dialog";
import { UserSettingsDialog } from "@/features/settings/user-settings-dialog";
import { TrainingPage } from "@/features/training/training-page";
import { ColumnsContext, useFrame } from "@/hooks/use-frame";
import { useTheme, type Theme } from "@/hooks/use-theme";
import { setLanguage, t } from "@/i18n";
import { api } from "@/lib/api";
import { SIDEBAR_WIDTH, SIDEBAR_WIDTH_COLLAPSED } from "@/lib/frame";
import { cn } from "@/lib/utils";

const COMPARE_STORAGE_KEY = "runningmate-compare";

const SIDEBAR_SIZES = {
  "--sidebar-width": `${SIDEBAR_WIDTH}px`,
  "--sidebar-width-icon": `${SIDEBAR_WIDTH_COLLAPSED}px`,
} as CSSProperties;

function App() {
  const queryClient = useQueryClient();
  const [viewMode, setViewMode] = useState<ViewMode>("All");
  const [page, setPage] = useState<Page>("calendar");
  // Lives here so another page doesn't take it back to today.
  const [shown, setShown] = useState<Shown>(THIS_MONTH);
  const [searchOpen, setSearchOpen] = useState(false);
  const [connector, setConnector] = useState<Connector | null>(null);
  const [aboutOpen, setAboutOpen] = useState(false);
  const [userSettingsOpen, setUserSettingsOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  // Lives here so the segment window can open the Compare page with its passes.
  const [comparison, setComparison] = useState<CompareSelection>(() =>
    parseSelection(localStorage.getItem(COMPARE_STORAGE_KEY)),
  );
  const { setTheme } = useTheme();
  // Re-renders the whole app when the language changes (see src/i18n).
  useTranslation();
  const frame = useFrame();
  const sync = useSyncState();
  const { data: info } = useQuery({ queryKey: ["appInfo"], queryFn: api.appInfo });

  const changeComparison = (next: CompareSelection) => {
    localStorage.setItem(COMPARE_STORAGE_KEY, JSON.stringify(next));
    setComparison(next);
  };
  const openComparison = (next: CompareSelection) => {
    changeComparison(next);
    setPage("compare");
  };

  const activities = page === "activities";
  /** The one way everything opens, from the sidebar, the menu and its shortcuts. */
  const open = (destination: Destination) => {
    switch (destination) {
      case "sync":
        return setConnector(lastConnector());
      case "search":
        setSearchOpen((open) => !activities || !open);
        return setPage("activities");
      case "settings":
        return setSettingsOpen(true);
      case "user":
        return setUserSettingsOpen(true);
      case "about":
        return setAboutOpen(true);
      default:
        return setPage(destination);
    }
  };

  // settings.json is the source of truth for the theme (shared with the Python app).
  useEffect(() => {
    api
      .getSettings()
      .then((settings) => {
        setTheme(settings.layout as Theme);
        setLanguage(settings.language);
      })
      .catch(() => {});
  }, [setTheme]);

  // Native menu items (src-tauri/src/menu.rs) arrive as `menu` events.
  const onMenu = useEffectEvent(open);
  useEffect(() => {
    const unlisten = listen<Destination>("menu", ({ payload }) => onMenu(payload));
    return () => {
      unlisten.then((stop) => stop());
    };
  }, []);

  // Weather and the AI summary are fetched in the background after an import.
  useEffect(() => {
    const unlisten = listen<number>("activity://updated", ({ payload }) => {
      queryClient.invalidateQueries({ queryKey: ["weather", payload] });
      queryClient.invalidateQueries({ queryKey: ["aiSummary", payload] });
    });
    return () => {
      unlisten.then((stop) => stop());
    };
  }, [queryClient]);

  // Passes over a new segment are found in the background.
  useEffect(() => {
    const unlisten = listen<number>("segments://updated", () => invalidateSegments(queryClient));
    return () => {
      unlisten.then((stop) => stop());
    };
  }, [queryClient]);

  // The list names the sport it shows, unless it is all of them.
  const sport = activities && viewMode !== "All" && VIEW_MODES.find((v) => v.mode === viewMode);
  const title = t(sport ? sport.label : pageTitle(page));
  const isStart = page === "calendar" || page === "dashboard";
  const subtitle = page === "daily-values" || (isStart && sync?.hasSynced) ? sync?.text : undefined;

  return (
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
          viewMode={viewMode}
          onViewModeChange={(mode) => {
            setViewMode(mode);
            setPage("activities");
          }}
          onOpen={open}
          searchOpen={searchOpen && activities}
          sync={sync}
          panel={frame.sidebar}
        />
        {/* Isolated, so maps with their high layers stay below the sidebar. */}
        <SidebarInset className="isolate h-svh min-w-0 overflow-hidden bg-page">
          <PageHeader title={title} subtitle={subtitle}>
            {isStart && (
              <PageAction label={t("Connections")} icon={RefreshCw} onClick={() => open("sync")} />
            )}
            {activities && (
              <PageAction
                label={t("Toggle details panel")}
                icon={PanelRight}
                aria-pressed={frame.details.open}
                onClick={() => frame.details.setOpen(!frame.details.open)}
              />
            )}
          </PageHeader>
          <div className="min-h-0 flex-1">
            <ColumnsContext value={frame.columns}>
              {page === "calendar" ? (
                <CalendarPage
                  shown={shown}
                  onShownChange={setShown}
                  view={viewMode}
                  onViewChange={setViewMode}
                  dataDir={info?.dataDir}
                  onList={() => setPage("activities")}
                  onHealth={() => setPage("health")}
                  onGoals={() => setPage("goals")}
                  onTraining={() => setPage("training")}
                />
              ) : page === "dashboard" ? (
                <DashboardPage
                  dataDir={info?.dataDir}
                  onHealth={() => setPage("health")}
                  onGoals={() => setPage("goals")}
                  onTraining={() => setPage("training")}
                />
              ) : page === "daily-values" ? (
                <DailyValuesPage
                  isPaired={sync?.isPaired}
                  onConnect={() => setConnector("iphone")}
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
              ) : page === "compare" ? (
                <ComparePage
                  selection={comparison}
                  onSelectionChange={changeComparison}
                  dataDir={info?.dataDir}
                />
              ) : (
                <ActivitiesPage
                  view={viewMode}
                  searchOpen={searchOpen}
                  onSearchOpenChange={setSearchOpen}
                  details={frame.details}
                  dataDir={info?.dataDir}
                />
              )}
            </ColumnsContext>
          </div>
        </SidebarInset>
        <ConnectorsDialog connector={connector} onConnectorChange={setConnector} />
        <AboutDialog open={aboutOpen} onOpenChange={setAboutOpen} />
        <UserSettingsDialog open={userSettingsOpen} onOpenChange={setUserSettingsOpen} />
        <SystemSettingsDialog
          open={settingsOpen}
          onOpenChange={setSettingsOpen}
          onUserSettings={() => {
            setSettingsOpen(false);
            open("user");
          }}
        />
      </SidebarProvider>
    </OpenCompareContext.Provider>
  );
}

export default App;
