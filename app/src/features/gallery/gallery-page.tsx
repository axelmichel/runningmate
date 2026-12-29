import { useQuery } from "@tanstack/react-query";
import { convertFileSrc } from "@tauri-apps/api/core";
import { Images, Link2, Play } from "lucide-react";
import { useMemo, useState } from "react";

import type { GalleryItem } from "@/bindings/GalleryItem";
import { Switch } from "@/components/choice";
import { MediaLightbox, type LightboxItem } from "@/components/media-lightbox";
import { HeadActions, HeadButton } from "@/components/page-head";
import { Skeleton } from "@/components/ui/skeleton";
import { SportChoices } from "@/features/activities/sport-choices";
import { SportTile } from "@/features/activities/sport-tile";
import type { ViewMode } from "@/features/activities/view-mode";
import { useToday } from "@/features/dashboard/use-today";
import { ActivityPage } from "@/features/detail/activity-page";
import { clickActivity } from "@/features/detail/open-activity";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate, formatShortDay } from "@/lib/format";

import { mediaCount } from "./media-count";

type Layout = "grid" | "activities";

const LAYOUT_STORAGE_KEY = "runningmate-gallery-layout";

const LAYOUTS: { layout: Layout; label: string }[] = [
  { layout: "grid", label: tk("Grid") },
  { layout: "activities", label: tk("By activity") },
];

function caption(item: GalleryItem): string {
  return [item.activityTitle, formatDate(item.activityDate)].filter(Boolean).join(" · ");
}

function Tile({ item, onOpen }: { item: GalleryItem; onOpen: () => void }) {
  const { media } = item;
  const src = convertFileSrc(media.filePath);
  return (
    <button
      type="button"
      title={caption(item)}
      className="relative h-[168px] overflow-hidden rounded-2xl bg-muted transition-opacity hover:opacity-85 focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:outline-none"
      onClick={onOpen}
    >
      {media.mediaType === "video" ? (
        <>
          {/* The first frame serves as the thumbnail. */}
          <video src={src} preload="metadata" muted className="size-full object-cover" />
          <Play className="absolute inset-0 m-auto size-8 text-white drop-shadow" />
        </>
      ) : (
        <img src={src} alt="" loading="lazy" className="size-full object-cover" />
      )}
      {media.linked && (
        <span className="absolute bottom-1 left-1 rounded bg-black/60 p-0.5 text-white">
          <Link2 className="size-3.5" />
        </span>
      )}
    </button>
  );
}

const GRID = "grid grid-cols-[repeat(auto-fill,minmax(11.5rem,1fr))] gap-3";

/** Every photo and video of all activities, as one grid or grouped by activity. */
export function GalleryPage({ dataDir }: { dataDir?: string }) {
  const [layout, setLayout] = useState<Layout>(() =>
    localStorage.getItem(LAYOUT_STORAGE_KEY) === "activities" ? "activities" : "grid",
  );
  const [view, setView] = useState<ViewMode>("All");
  const [viewing, setViewing] = useState<number | null>(null);
  const [isSlideshow, setSlideshow] = useState(false);
  const today = useToday();
  const openMedia = (index: number, slideshow = false) => {
    setSlideshow(slideshow);
    setViewing(index);
  };
  const [detailId, setDetailId] = useState<number | null>(null);
  const { data = [], isPending } = useQuery({ queryKey: ["gallery"], queryFn: api.galleryMedia });

  const items = useMemo(
    () => data.filter((item) => view === "All" || item.viewMode === view),
    [data, view],
  );
  // Items of one activity follow each other, so grouping keeps the order of the grid.
  const groups = useMemo(() => {
    const out: { activityId: number; first: number; items: GalleryItem[] }[] = [];
    items.forEach((item, i) => {
      const last = out.at(-1);
      if (last?.activityId === item.activityId) last.items.push(item);
      else out.push({ activityId: item.activityId, first: i, items: [item] });
    });
    return out;
  }, [items]);
  const slides = useMemo<LightboxItem[]>(
    () =>
      items.map((item) => ({
        media: item.media,
        caption: caption(item),
        activityId: item.activityId,
      })),
    [items],
  );
  const activityIds = groups.map((g) => g.activityId);
  const neighbour = (step: number) => {
    const next = detailId === null ? -1 : activityIds.indexOf(detailId) + step;
    return next >= 0 && next < activityIds.length && detailId !== null
      ? () => setDetailId(activityIds[next])
      : undefined;
  };
  const chooseLayout = (next: Layout) => {
    localStorage.setItem(LAYOUT_STORAGE_KEY, next);
    setLayout(next);
  };

  return (
    <div className="flex h-full flex-col gap-[18px] overflow-y-auto px-7 pt-px pb-8">
      <HeadActions>
        {/* One alone doesn't make a slideshow. */}
        <HeadButton disabled={items.length < 2} onClick={() => openMedia(0, true)}>
          <Play />
          {t("Slideshow")}
        </HeadButton>
      </HeadActions>
      <div className="flex flex-wrap items-center justify-between gap-4">
        <SportChoices value={view} onChange={setView} />
        <div className="flex items-center gap-3.5">
          <span className="text-sm text-muted-foreground">
            {t("{{count}} photos and videos", { count: items.length })}
          </span>
          <Switch
            label={t("Layout")}
            options={LAYOUTS.map(({ layout: value, label }) => ({ value, label: t(label) }))}
            value={layout}
            onChange={chooseLayout}
            className="w-[300px]"
          />
        </div>
      </div>

      {isPending ? (
        <div className={GRID}>
          {Array.from({ length: 12 }, (_, i) => (
            <Skeleton key={i} className="h-[168px] rounded-2xl" />
          ))}
        </div>
      ) : items.length === 0 ? (
        <div className="flex flex-1 flex-col items-center justify-center gap-2 text-sm text-muted-foreground">
          <Images className="size-8" />
          {t("No photos or videos yet. Add them to an activity on its edit page.")}
        </div>
      ) : layout === "grid" ? (
        <div className={GRID}>
          {items.map((item, i) => (
            <Tile key={item.media.id} item={item} onOpen={() => openMedia(i)} />
          ))}
        </div>
      ) : (
        <div className="grid gap-[18px]">
          {groups.map((group) => {
            const head = group.items[0];
            return (
              <section key={group.activityId} className="grid gap-3">
                <button
                  type="button"
                  title={t("Open details")}
                  className="group flex w-fit max-w-full items-center gap-3 rounded-[12px] text-left focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:outline-none"
                  onClick={() => clickActivity(group.activityId, setDetailId)}
                >
                  <SportTile view={head.viewMode} size={40} />
                  <span className="grid min-w-0">
                    <span
                      data-private
                      className="truncate text-base leading-[21px] font-semibold group-hover:underline"
                    >
                      {head.activityTitle}
                    </span>
                    <span className="text-[13px] leading-[18px] text-muted-foreground">
                      {`${formatShortDay(head.activityDate, today)} · ${mediaCount(group.items)}`}
                    </span>
                  </span>
                </button>
                <div className={GRID}>
                  {group.items.map((item, i) => (
                    <Tile
                      key={item.media.id}
                      item={item}
                      onOpen={() => openMedia(group.first + i)}
                    />
                  ))}
                </div>
              </section>
            );
          })}
        </div>
      )}

      <MediaLightbox
        items={slides}
        index={viewing}
        onIndexChange={setViewing}
        startsPlaying={isSlideshow}
        onOpenActivity={(clicked) =>
          clickActivity(clicked, (id) => {
            setViewing(null);
            setDetailId(id);
          })
        }
      />
      <ActivityPage
        activityId={detailId}
        onClose={() => setDetailId(null)}
        onPrevious={neighbour(-1)}
        onNext={neighbour(1)}
        dataDir={dataDir}
      />
    </div>
  );
}
