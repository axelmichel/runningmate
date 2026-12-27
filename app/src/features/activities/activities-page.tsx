import { keepPreviousData, useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useCallback, useMemo, useState } from "react";
import { toast } from "sonner";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { Card, CardContent } from "@/components/ui/card";
import { ScrollArea } from "@/components/ui/scroll-area";
import { useToday } from "@/features/dashboard/use-today";
import { ActivityDetailDialog } from "@/features/detail/activity-detail-dialog";
import { invalidateGoals } from "@/features/goals/goal-math";
import { invalidateTraining } from "@/features/training/training-math";
import { invalidateSegments } from "@/features/segments/segment-math";
import type { SidePanel } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { cn } from "@/lib/utils";

import { ActivityHeatmap } from "./activity-heatmap";
import { ActivityPanel } from "./activity-panel";
import { ActivityTable, type Sort } from "./activity-table";
import { heatmapEnd } from "./heatmap";
import { InfoCards } from "./info-cards";
import { SearchBar } from "./search-bar";
import { withSearch } from "./search-query";

const PAGE_SIZE = 25;
const DEFAULT_SORT: Sort = { field: "date", direction: "desc" };

type ActivitiesPageProps = {
  view: ViewMode;
  searchOpen: boolean;
  onSearchOpenChange: (open: boolean) => void;
  /** The details panel at the right: the third column, or over the table where there is none. */
  details: SidePanel;
  dataDir?: string;
};

export function ActivitiesPage({
  view,
  searchOpen,
  onSearchOpenChange,
  details,
  dataDir,
}: ActivitiesPageProps) {
  const queryClient = useQueryClient();
  const [filter, setFilter] = useState<ActivityFilter>({});
  const [sort, setSort] = useState<Sort>(DEFAULT_SORT);
  const [pageIndex, setPageIndex] = useState(0);
  const [activeId, setActiveId] = useState<number | null>(null);
  const [detailId, setDetailId] = useState<number | null>(null);

  // Switching view keeps the filter but starts over on page one, as the Python app did.
  const [shownView, setShownView] = useState(view);
  if (shownView !== view) {
    setShownView(view);
    setPageIndex(0);
    setActiveId(null);
    setSort(DEFAULT_SORT);
  }

  const changeFilter = useCallback((next: ActivityFilter) => {
    setFilter(next);
    setPageIndex(0);
  }, []);

  // What's queried: the search box's distance shortcuts taken out of the text.
  const query = useMemo(() => withSearch(filter), [filter]);

  const page = useQuery({
    queryKey: ["activities", view, query, sort, pageIndex],
    queryFn: () =>
      api.listActivities({
        viewMode: view,
        offset: pageIndex * PAGE_SIZE,
        limit: PAGE_SIZE,
        sortField: sort.field,
        sortDirection: sort.direction,
        filter: query,
      }),
    placeholderData: keepPreviousData,
  });
  const summary = useQuery({
    queryKey: ["activities", "summary", view, query],
    queryFn: () => api.activitySummary(view, query),
  });
  const heatmap = useQuery({
    queryKey: ["activities", "heatmap", view, query],
    queryFn: () => api.activityHeatmap(view, query),
  });
  // Without a selection the panel shows the latest activity of the view.
  const latest = useQuery({
    queryKey: ["activities", "latest", view],
    queryFn: () =>
      api.listActivities({
        viewMode: view,
        offset: 0,
        limit: 1,
        sortField: "date",
        sortDirection: "desc",
        filter: {},
      }),
  });

  const remove = useMutation({
    mutationFn: (id: number) => api.deleteActivity(id),
    onSuccess: (_, id) => {
      toast.success(t("Activity deleted"));
      if (activeId === id) setActiveId(null);
      queryClient.invalidateQueries({ queryKey: ["activities"] });
      invalidateSegments(queryClient);
      invalidateGoals(queryClient);
      invalidateTraining(queryClient);
      // Its photos and videos are gone too.
      queryClient.invalidateQueries({ queryKey: ["gallery"] });
      queryClient.invalidateQueries({ queryKey: ["recentPhotos"] });
    },
    onError: (error) =>
      toast.error(t("Could not delete the activity: {{error}}", { error: String(error) })),
  });

  const reimport = useMutation({
    mutationFn: (id: number) => api.reimportActivity(id),
    onSuccess: (_, id) => {
      toast.success(t("Activity recomputed from its TCX file"));
      queryClient.invalidateQueries({ queryKey: ["activities"] });
      queryClient.invalidateQueries({ queryKey: ["activity", id] });
      queryClient.invalidateQueries({ queryKey: ["bestPerformances", id] });
      invalidateSegments(queryClient);
      invalidateGoals(queryClient);
      invalidateTraining(queryClient);
    },
    onError: (error) => toast.error(t("Could not re-import: {{error}}", { error: String(error) })),
  });

  const uploadGarmin = useMutation({
    mutationFn: (id: number) => api.garminUpload([id]),
    onSuccess: (summary, id) => {
      if (summary.imported > 0) toast.success(t("Uploaded to Garmin Connect"));
      else if (summary.duplicates > 0) toast.info(t("Garmin Connect already has this activity"));
      else toast.error(t("The upload to Garmin Connect failed"));
      queryClient.invalidateQueries({ queryKey: ["links", id] });
    },
    onError: (error) =>
      toast.error(
        String(error).includes("garmin-sign-in-required")
          ? t("Sign in to Garmin Connect under Connections first.")
          : t("The upload to Garmin Connect failed"),
      ),
  });

  // Previous/next in the detail window follow the table order across pages: within the page
  // the neighbour is at hand, at a page edge it's fetched and the table turns the page too.
  const rows = page.data?.rows ?? [];
  const total = page.data?.total ?? 0;
  const onPage = rows.some((row) => row.id === detailId);
  // A reload can push the open activity off the loaded page. It's then looked for around where
  // it was last seen, so previous and next keep working.
  const [seenAt, setSeenAt] = useState<number | null>(null);
  const lost = !onPage && detailId !== null && seenAt !== null;
  const around = useQuery({
    // Not keyed by `seenAt`: positions from several cached windows could disagree and send the
    // state update below back and forth for good.
    queryKey: ["activities", "around", view, query, sort],
    queryFn: async () => {
      const offset = Math.max(0, seenAt! - PAGE_SIZE);
      const found = await api.listActivities({
        viewMode: view,
        offset,
        limit: 2 * PAGE_SIZE + 1,
        sortField: sort.field,
        sortDirection: sort.direction,
        filter: query,
      });
      return { offset, rows: found.rows };
    },
    enabled: lost,
  });
  const near = onPage ? { offset: pageIndex * PAGE_SIZE, rows } : lost ? around.data : undefined;
  const detailIndex = near?.rows.findIndex((row) => row.id === detailId) ?? -1;
  const detailPosition = detailIndex < 0 ? -1 : near!.offset + detailIndex;
  // A window still loading may be an old one, which would move the search to the wrong place.
  if (detailPosition >= 0 && detailPosition !== seenAt && !around.isFetching) {
    setSeenAt(detailPosition);
  }
  const showActivity = (id: number) => {
    setDetailId(id);
    setActiveId(id);
  };
  const step = async (delta: -1 | 1) => {
    const position = detailPosition + delta;
    const neighbour = near?.rows[detailIndex + delta];
    if (neighbour) {
      setPageIndex(Math.floor(position / PAGE_SIZE));
      showActivity(neighbour.id);
      return;
    }
    try {
      const found = await queryClient.fetchQuery({
        queryKey: ["activities", "at", view, query, sort, position],
        queryFn: () =>
          api.listActivities({
            viewMode: view,
            offset: position,
            limit: 1,
            sortField: sort.field,
            sortDirection: sort.direction,
            filter: query,
          }),
      });
      const next = found.rows[0];
      if (!next) return;
      setPageIndex(Math.floor(position / PAGE_SIZE));
      showActivity(next.id);
    } catch (error) {
      toast.error(String(error));
    }
  };
  const canStep = (delta: -1 | 1) =>
    detailPosition >= 0 && detailPosition + delta >= 0 && detailPosition + delta < total;

  const today = useToday();
  const heatmapEndDate = useMemo(() => heatmapEnd(query, today), [query, today]);
  const panelId = activeId ?? latest.data?.rows[0]?.id;

  return (
    <div className="relative flex h-full min-h-0 px-7 pt-px pb-8">
      <div className="flex min-w-0 flex-1 flex-col gap-3.5">
        {searchOpen && (
          <SearchBar
            filter={filter}
            onFilterChange={changeFilter}
            onClose={() => onSearchOpenChange(false)}
          />
        )}
        <InfoCards summary={summary.data} />
        <Card size="sm">
          <CardContent>
            <ActivityHeatmap days={heatmap.data ?? []} end={heatmapEndDate} />
          </CardContent>
        </Card>
        <ActivityTable
          view={view}
          page={page.data}
          pageIndex={pageIndex}
          pageSize={PAGE_SIZE}
          onPageChange={setPageIndex}
          sort={sort}
          onSortChange={(next) => {
            setSort(next);
            setPageIndex(0);
          }}
          activeId={panelId ?? null}
          onActivate={setActiveId}
          onDelete={(row) => remove.mutate(row.id)}
          onReimport={(row) => reimport.mutate(row.id)}
          onOpenDetails={(row) => showActivity(row.id)}
          onUploadGarmin={(row) => uploadGarmin.mutate(row.id)}
        />
      </div>
      {/* Slides in and out like the left sidebar; the inner width stays fixed while animating. */}
      <aside
        aria-hidden={!details.open}
        inert={!details.open}
        className={cn(
          "shrink-0 overflow-hidden transition-[width] duration-200 ease-linear",
          details.open ? "w-[382px]" : "w-0",
          details.floats &&
            "absolute inset-y-0 right-0 z-20 w-[406px] border-l bg-page pb-8 shadow-xl",
        )}
      >
        <ScrollArea className="h-full w-[382px] pl-6">
          <ActivityPanel activityId={panelId} dataDir={dataDir} onOpenDetails={showActivity} />
        </ScrollArea>
      </aside>
      <ActivityDetailDialog
        activityId={detailId}
        onClose={() => setDetailId(null)}
        onPrevious={canStep(-1) ? () => void step(-1) : undefined}
        onNext={canStep(1) ? () => void step(1) : undefined}
        dataDir={dataDir}
      />
    </div>
  );
}
