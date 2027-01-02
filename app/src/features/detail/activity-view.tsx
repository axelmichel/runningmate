import { useQuery } from "@tanstack/react-query";
import { ChevronLeft, ChevronRight, Ellipsis } from "lucide-react";
import { useState } from "react";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import { Switch } from "@/components/choice";
import { PageAction, PageHeader } from "@/components/page";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { Skeleton } from "@/components/ui/skeleton";
import { atTime, dayTitle } from "@/features/calendar/period-texts";
import { localDay } from "@/features/dashboard/dashboard";
import { useToday } from "@/features/dashboard/use-today";
import { ShareTab } from "@/features/share/share-tab";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { ActivityMenuItems, DeleteActivityDialog } from "./activity-actions";
import { AnalysisTab } from "./analysis-tab";
import { EditTab } from "./edit-tab";
import { FixTab } from "./fix-tab";
import { MapTab } from "./map-tab";
import { OverviewTab } from "./overview-tab";
import { RouteSegmentsTab } from "./route-segments-tab";
import { SegmentsTab } from "./segments-tab";
import { useGuard } from "./use-unsaved-guard";

export type Tab =
  "overview" | "analysis" | "map" | "kilometers" | "segments" | "share" | "edit" | "fix";

const tabs = (): { value: Tab; label: string }[] => [
  { value: "overview", label: t("Overview", { context: "activity" }) },
  { value: "analysis", label: t("Analysis") },
  { value: "map", label: t("Map") },
  { value: "kilometers", label: t("Kilometers") },
  { value: "segments", label: t("Segments", { context: "activity" }) },
  { value: "share", label: t("Share") },
  { value: "edit", label: t("Edit") },
  { value: "fix", label: t("Fix") },
];

/** "Thu, Dec 24 · 7:12 AM · Running · Berlin" */
function aboutOf({ date, typeDetail, activityType, location }: ActivityDetail, today: string) {
  return [
    ...(date === null ? [] : [dayTitle(localDay(new Date(date * 1000)), today), atTime(date)]),
    t(typeDetail || activityType || ""),
    location,
  ]
    .filter(Boolean)
    .join(" · ");
}

function Content({
  activity,
  dataDir,
  tab,
  onTabChange,
  openTab,
  onDelete,
}: {
  activity: ActivityDetail;
  dataDir?: string;
  tab: Tab;
  /** At once, such as after saving. */
  onTabChange: (tab: Tab) => void;
  /** Asks first when there are unsaved edits. */
  openTab: (tab: Tab) => void;
  onDelete: () => void;
}) {
  const { id, viewMode: view } = activity;
  switch (tab) {
    case "overview":
      return <OverviewTab activity={activity} dataDir={dataDir} onOpen={openTab} />;
    case "analysis":
      return <AnalysisTab activity={activity} />;
    case "map":
      return <MapTab activityId={id} view={view} />;
    case "kilometers":
      return <SegmentsTab activityId={id} view={view} />;
    case "segments":
      return <RouteSegmentsTab activityId={id} view={view} />;
    case "share":
      return <ShareTab activity={activity} />;
    case "edit":
      return (
        <EditTab activity={activity} onClose={() => onTabChange("overview")} onDelete={onDelete} />
      );
    case "fix":
      return <FixTab activityId={id} view={view} />;
  }
}

/** An activity with its tabs: a page of the main window, and all of a window of its own. */
export function ActivityView({
  activityId,
  dataDir,
  tab,
  onTabChange,
  onBack,
  onPrevious,
  onNext,
  onDeleted,
}: {
  activityId: number;
  dataDir?: string;
  /** `null` until one is picked. */
  tab: Tab | null;
  onTabChange: (tab: Tab) => void;
  /** Back to the page it was opened from; a window of its own has none. */
  onBack?: () => void;
  onPrevious?: () => void;
  onNext?: () => void;
  onDeleted: () => void;
}) {
  const guard = useGuard();
  const today = localDay(useToday());
  const [deleting, setDeleting] = useState<ActivityDetail | null>(null);
  const {
    data: activity,
    isError,
    isFetchedAfterMount,
  } = useQuery({
    queryKey: ["activity", activityId],
    queryFn: () => api.getActivity(activityId),
  });
  // Unreviewed activities (no edit, comment or media yet) open on the edit page. That is settled
  // once the activity is loaded: a photo added there makes it reviewed, but must not lead away
  // from what is typed.
  const [opened, setOpened] = useState<{ id: number; tab: Tab } | null>(null);
  const first: Tab = !activity || activity.reviewed ? "overview" : "edit";
  if (activity && isFetchedAfterMount && opened?.id !== activityId) {
    setOpened({ id: activityId, tab: first });
  }
  const current: Tab = tab ?? (opened?.id === activityId ? opened.tab : first);
  const openTab = (next: Tab) => {
    if (next !== current) guard(() => onTabChange(next));
  };

  return (
    <>
      <PageHeader
        isPrivate
        title={activity?.title || t("Activity")}
        subtitle={activity && aboutOf(activity, today)}
        leading={onBack && <PageAction label={t("Back")} icon={ChevronLeft} onClick={onBack} />}
      >
        {activity && !isError && (
          <DropdownMenu>
            <DropdownMenuTrigger asChild>
              <PageAction label={t("Activity actions")} icon={Ellipsis} />
            </DropdownMenuTrigger>
            <DropdownMenuContent align="end">
              <ActivityMenuItems id={activityId} onDelete={() => setDeleting(activity)} />
            </DropdownMenuContent>
          </DropdownMenu>
        )}
        {(onPrevious || onNext) && (
          <>
            <PageAction
              label={t("Previous activity")}
              icon={ChevronLeft}
              disabled={!onPrevious}
              onClick={onPrevious}
            />
            <PageAction
              label={t("Next activity")}
              icon={ChevronRight}
              disabled={!onNext}
              onClick={onNext}
            />
          </>
        )}
      </PageHeader>
      {/* Deleted meanwhile, such as in another window. */}
      {isError ? (
        <p className="px-7 text-sm text-muted-foreground">{t("This activity no longer exists.")}</p>
      ) : (
        <>
          <div className="shrink-0 overflow-x-auto px-7 pb-[18px]">
            <Switch
              label={t("Activity")}
              options={tabs()}
              value={activity ? current : null}
              onChange={openTab}
              className="w-full max-w-[936px] min-w-min auto-cols-[minmax(max-content,1fr)]"
            />
          </div>
          <div
            data-slot="activity-content"
            className="scrollbar-visible min-h-0 flex-1 overflow-auto px-7 pt-px pb-8"
          >
            {activity ? (
              <Content
                // Nothing typed or picked for one activity stays for the next.
                key={activityId}
                activity={activity}
                dataDir={dataDir}
                tab={current}
                onTabChange={onTabChange}
                openTab={openTab}
                onDelete={() => setDeleting(activity)}
              />
            ) : (
              <Skeleton className="size-full" />
            )}
          </div>
        </>
      )}
      <DeleteActivityDialog
        activity={deleting}
        onClose={() => setDeleting(null)}
        onDeleted={onDeleted}
      />
    </>
  );
}
