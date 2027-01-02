import { useQueryClient } from "@tanstack/react-query";
import { ChartNoAxesCombined, ChevronDown, Plus, Route, X } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { HeadActions, HeadButton } from "@/components/page-head";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuSeparator,
  DropdownMenuSub,
  DropdownMenuSubContent,
  DropdownMenuSubTrigger,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { Label } from "@/components/ui/label";
import { ActivityPage } from "@/features/detail/activity-page";
import { clickActivity } from "@/features/detail/open-activity";
import { useSegmentEfforts } from "@/features/segments/use-segment-efforts";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { ActivityPicker } from "./activity-picker";
import { OverlayCharts, RaceChart, SplitsChart } from "./compare-charts";
import { EffectFigures, KeyFigures, Swatch, ZoneFigures } from "./compare-figures";
import {
  addActivities,
  EMPTY_SELECTION,
  MAX_COMPARE,
  onFoot,
  pickPasses,
  removeActivity,
  segmentSelection,
  speedMode,
  type CompareSelection,
} from "./compare-math";
import { useCompareData, type CompareEntry } from "./use-compare-data";

type Order = "fastest" | "latest";

/** A selected activity: opens it on click; its menu adds similar activities or segment passes. */
function Chip({
  entry,
  full,
  onClick,
  onOpen,
  onRemove,
  onSimilar,
  onPasses,
}: {
  entry: CompareEntry;
  full: boolean;
  onClick: () => void;
  /** From the menu, where a second click means nothing. */
  onOpen: () => void;
  onRemove: () => void;
  onSimilar: () => void;
  onPasses: (segment: { id: number; title: string }, order: Order) => void;
}) {
  const [menuOpen, setMenuOpen] = useState(false);
  const { data: efforts = [] } = useSegmentEfforts(entry.id, menuOpen);
  // An activity can pass a segment more than once; it's listed once.
  const segments = efforts.filter(
    (effort, i) => efforts.findIndex((e) => e.segmentId === effort.segmentId) === i,
  );
  const passes = (order: Order) => (
    <DropdownMenuSubContent className="max-w-72">
      {segments.length === 0 ? (
        <DropdownMenuItem disabled>{t("This activity passes no segment.")}</DropdownMenuItem>
      ) : (
        segments.map((effort) => (
          <DropdownMenuItem
            key={effort.segmentId}
            onSelect={() => onPasses({ id: effort.segmentId, title: effort.title }, order)}
          >
            <Route />
            <span data-private className="truncate">
              {effort.title}
            </span>
          </DropdownMenuItem>
        ))
      )}
    </DropdownMenuSubContent>
  );
  return (
    <div className="flex h-11 max-w-80 min-w-0 items-center rounded-[14px] border bg-card pr-1 text-sm">
      <button
        type="button"
        title={t("Open details")}
        className="flex h-full min-w-0 items-center gap-2.5 rounded-l-[14px] pr-1.5 pl-3.5 hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:outline-none"
        onClick={onClick}
      >
        <Swatch color={entry.color} className="size-3 rounded-[4px]" />
        <span className="shrink-0 font-semibold">{entry.label}</span>
        <span data-private className="truncate text-muted-foreground">
          {entry.missing ? t("Not found") : entry.detail?.title}
        </span>
      </button>
      <DropdownMenu open={menuOpen} onOpenChange={setMenuOpen}>
        <DropdownMenuTrigger asChild>
          <Button variant="ghost" size="icon-xs" aria-label={t("More")} title={t("More")}>
            <ChevronDown />
          </Button>
        </DropdownMenuTrigger>
        <DropdownMenuContent align="start">
          <DropdownMenuItem onSelect={onOpen}>{t("Open details")}</DropdownMenuItem>
          <DropdownMenuSeparator />
          <DropdownMenuItem disabled={full || entry.missing} onSelect={onSimilar}>
            {t("Add similar activities")}
          </DropdownMenuItem>
          <DropdownMenuSub>
            <DropdownMenuSubTrigger>{t("Fastest passes of a segment")}</DropdownMenuSubTrigger>
            {passes("fastest")}
          </DropdownMenuSub>
          <DropdownMenuSub>
            <DropdownMenuSubTrigger>{t("Latest passes of a segment")}</DropdownMenuSubTrigger>
            {passes("latest")}
          </DropdownMenuSub>
          <DropdownMenuSeparator />
          <DropdownMenuItem onSelect={onRemove}>{t("Remove")}</DropdownMenuItem>
        </DropdownMenuContent>
      </DropdownMenu>
      <Button
        variant="ghost"
        size="icon-xs"
        aria-label={t("Remove")}
        title={t("Remove")}
        onClick={onRemove}
      >
        <X />
      </Button>
    </div>
  );
}

/**
 * Up to ten activities of any sport side by side: key figures, the tracks over distance or
 * time, a virtual race, splits, training effect and heart-rate zones.
 */
export function ComparePage({
  selection,
  onSelectionChange,
  dataDir,
}: {
  selection: CompareSelection;
  onSelectionChange: (selection: CompareSelection) => void;
  dataDir?: string;
}) {
  const queryClient = useQueryClient();
  const [pickerOpen, setPickerOpen] = useState(false);
  const [detailId, setDetailId] = useState<number | null>(null);
  const open = (id: number) => clickActivity(id, setDetailId);
  const [onlySegment, setOnlySegment] = useState(true);
  // A new comparison from the segment window (opened within an activity) closes it.
  const [current, setCurrent] = useState(selection);
  if (current !== selection) {
    setCurrent(selection);
    if (selection.segment !== current.segment) {
      setDetailId(null);
      setOnlySegment(true);
    }
  }
  const entries = useCompareData(selection);
  const shown = entries.filter((e) => !e.missing);
  const ids = selection.items.map((item) => item.id);
  const full = ids.length >= MAX_COMPARE;
  const stretched = selection.segment !== null && onlySegment;
  const views = shown.map((e) => e.view);
  const mixed = speedMode(views) === "speed" && views.some(onFoot);

  const toggle = (id: number) =>
    onSelectionChange(
      ids.includes(id) ? removeActivity(selection, id) : addActivities(selection, [id]),
    );
  const addSimilar = async (id: number) => {
    try {
      const similar = (await api.similarActivities(id, MAX_COMPARE)).filter(
        (other) => !ids.includes(other),
      );
      if (!similar.length) {
        toast.info(t("No similar activities: same sport, start within 200 m, distance ±5 %."));
        return;
      }
      const next = addActivities(selection, similar);
      onSelectionChange(next);
      toast.success(
        t("Added {{count}} similar activities", {
          count: next.items.length - selection.items.length,
        }),
      );
    } catch (error) {
      toast.error(t("Could not find similar activities: {{error}}", { error: String(error) }));
    }
  };
  const addPasses = async (id: number, segment: { id: number; title: string }, order: Order) => {
    try {
      const detail = await queryClient.fetchQuery({
        queryKey: ["routeSegment", segment.id],
        queryFn: () => api.getSegment(segment.id),
      });
      onSelectionChange(segmentSelection(segment, pickPasses(detail.leaderboard, order, id)));
    } catch (error) {
      toast.error(t("Could not load the segment: {{error}}", { error: String(error) }));
    }
  };
  const neighbour = (step: number) => {
    const next = detailId === null ? -1 : ids.indexOf(detailId) + step;
    return next >= 0 && next < ids.length && detailId !== null
      ? () => setDetailId(ids[next])
      : undefined;
  };

  return (
    // A scrolling block with a grid inside: grid rows are always as tall as their content, so no
    // card is squeezed into the window height and cut off.
    <div className="h-full overflow-y-auto">
      <div className="grid min-h-full content-start gap-[18px] px-7 pt-px pb-8">
        <HeadActions>
          <HeadButton isPrimary disabled={full} onClick={() => setPickerOpen(true)}>
            <Plus />
            {t("Add activity")}
          </HeadButton>
        </HeadActions>
        <div className="flex flex-wrap items-center gap-2 empty:hidden">
          {entries.map((entry) => (
            <Chip
              key={entry.id}
              entry={entry}
              full={full}
              onClick={() => open(entry.id)}
              onOpen={() => setDetailId(entry.id)}
              onRemove={() => onSelectionChange(removeActivity(selection, entry.id))}
              onSimilar={() => void addSimilar(entry.id)}
              onPasses={(segment, order) => void addPasses(entry.id, segment, order)}
            />
          ))}
          {ids.length > 0 && (
            <>
              <span className="text-[13px] text-muted-foreground">
                {t("{{count}} of {{max}}", { count: ids.length, max: MAX_COMPARE })}
              </span>
              <Button size="sm" variant="ghost" onClick={() => onSelectionChange(EMPTY_SELECTION)}>
                {t("Clear")}
              </Button>
            </>
          )}
        </div>

        {selection.segment && (
          <div className="flex flex-wrap items-center gap-x-4 gap-y-2 text-sm">
            <span className="flex min-w-0 items-center gap-1.5">
              <Route className="size-4 shrink-0 text-primary" />
              {t("Passes of the segment")}
              <span data-private className="truncate font-medium">
                {selection.segment.title}
              </span>
            </span>
            <div className="flex items-center gap-2">
              <Checkbox
                id="compare-only-segment"
                checked={onlySegment}
                onCheckedChange={(checked) => setOnlySegment(checked === true)}
              />
              <Label htmlFor="compare-only-segment">{t("Only the segment")}</Label>
            </div>
          </div>
        )}

        {ids.length === 0 ? (
          <div className="flex min-h-[50vh] flex-col items-center justify-center gap-2 text-center text-sm text-muted-foreground">
            <ChartNoAxesCombined className="size-8" />
            <p>{t("Compare up to 10 activities of any sport.")}</p>
            <p className="max-w-md">
              {t(
                "Add them with “Add activity”, or add one and use its menu to add similar activities or the passes of a segment. The segment window has a Compare button too.",
              )}
            </p>
          </div>
        ) : (
          <>
            {mixed && (
              <p className="text-xs text-muted-foreground">
                {t("With rides among them, runs and walks are shown as speed too (km/h).")}
              </p>
            )}
            {stretched && (
              <p className="text-xs text-muted-foreground">
                {t("Training effect and heart-rate zones are those of the whole activities.")}
              </p>
            )}
            <KeyFigures entries={shown} stretched={stretched} />
            <OverlayCharts
              entries={shown}
              stretched={stretched}
              onOpen={open}
              race={<RaceChart entries={shown} stretched={stretched} onOpen={open} />}
            >
              <SplitsChart entries={shown} stretched={stretched} onOpen={open} />
            </OverlayCharts>
            <EffectFigures entries={shown} />
            <ZoneFigures entries={shown} />
          </>
        )}

        <ActivityPicker
          open={pickerOpen}
          onOpenChange={setPickerOpen}
          selected={ids}
          onToggle={toggle}
        />
        <ActivityPage
          activityId={detailId}
          onClose={() => setDetailId(null)}
          onPrevious={neighbour(-1)}
          onNext={neighbour(1)}
          dataDir={dataDir}
        />
      </div>
    </div>
  );
}
