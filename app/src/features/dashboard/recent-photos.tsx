import { useQuery } from "@tanstack/react-query";
import { convertFileSrc } from "@tauri-apps/api/core";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { during } from "@/features/activities/search-query";
import { t } from "@/i18n";
import { api } from "@/lib/api";

/** Photos in the row. */
const PHOTOS = 24;

/**
 * The latest photos of the view's activities that match the filter, up to `until` (Unix timestamp)
 * when looking back.
 */
export function RecentPhotos({
  view,
  filter,
  until,
  onOpen,
}: {
  view: ViewMode;
  filter: ActivityFilter;
  until?: number;
  onOpen: (id: number) => void;
}) {
  const query = during(filter, { maxDate: until });
  const { data: photos = [] } = useQuery({
    queryKey: ["recentPhotos", PHOTOS, view, query],
    queryFn: () => api.recentPhotos(PHOTOS, view, query),
  });
  if (photos.length === 0) return null;
  return (
    <div className="flex gap-2 overflow-x-auto pb-1">
      {photos.map(({ activityId, media }) => (
        <button
          key={media.id}
          type="button"
          title={t("Open details")}
          className="size-[84px] shrink-0 overflow-hidden rounded-[14px] bg-muted transition-opacity hover:opacity-85 focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:outline-none"
          onClick={() => onOpen(activityId)}
        >
          <img
            src={convertFileSrc(media.filePath)}
            alt=""
            loading="lazy"
            className="size-full object-cover"
          />
        </button>
      ))}
    </div>
  );
}
