import {
  AlignCenterHorizontal,
  AlignCenterVertical,
  AlignEndHorizontal,
  AlignEndVertical,
  AlignHorizontalSpaceAround,
  AlignStartHorizontal,
  AlignStartVertical,
  AlignVerticalSpaceAround,
  type LucideIcon,
} from "lucide-react";

import { Button } from "@/components/ui/button";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { SectionCard } from "@/features/detail/section-card";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";

import type { Alignment, Axis } from "./share-arrange";
import { ColorChoice, Range, Section, Tick } from "./share-controls";
import { GRID_DIVISIONS, STAT_LABELS, type ElementId, type Scene } from "./share-scene";

/** What is selected on the image: how it looks and where it is. */
export function SelectionPanel({
  scene,
  set,
  shown,
  selected,
  units,
  isGrouped,
  isRide,
  onAlign,
  onDistribute,
  onGroup,
  onUngroup,
  onReset,
}: {
  scene: Scene;
  set: (patch: Partial<Scene>) => void;
  /** What is on the image. */
  shown: ElementId[];
  selected: ElementId[];
  /** What of the selection moves together. */
  units: ElementId[][];
  /** Something of it belongs to a group. */
  isGrouped: boolean;
  isRide: boolean;
  onAlign: (alignment: Alignment) => void;
  onDistribute: (axis: Axis) => void;
  onGroup: () => void;
  onUngroup: () => void;
  onReset: () => void;
}) {
  const { route, info, grid } = scene;
  const nameOf = (id: ElementId) =>
    id === "route" ? t("Route") : id === "pace" && isRide ? t("Average speed") : t(STAT_LABELS[id]);
  const none = selected.length === 0;
  // One unit lines up on the image, several with each other.
  const onImage = units.length === 1;
  // With nothing selected, the look of everything there is.
  const styled = none ? shown : selected;

  const tool = (label: string, Icon: LucideIcon, onClick: () => void) => (
    <Button
      key={label}
      variant="outline"
      aria-label={label}
      title={label}
      disabled={none}
      className="h-10 min-w-0 rounded-xl px-0"
      onClick={onClick}
    >
      <Icon />
    </Button>
  );

  return (
    <SectionCard
      title={
        none
          ? t("Nothing selected")
          : selected.length === 1
            ? nameOf(selected[0])
            : t("{{count}} selected", { count: selected.length })
      }
      className="gap-4"
    >
      <p className="-mt-3 text-[13px] leading-[19px] text-muted-foreground">
        {t("Click to select, Shift-click to add more; drag to move, arrow keys to nudge.")}
      </p>
      {styled.includes("route") && (
        <Section title={selected.length === 1 ? undefined : t("Route")}>
          <ColorChoice
            value={route.color}
            onChange={(color) => set({ route: { ...route, color } })}
          />
          <Range
            label={t("Size")}
            text={`${formatNumber(route.size * 100)} %`}
            min={0.2}
            max={1.2}
            step={0.05}
            value={route.size}
            onChange={(size) => set({ route: { ...route, size } })}
          />
          <Range
            label={t("Line width")}
            text={formatNumber(route.lineWidth, 1)}
            min={0.3}
            max={3}
            step={0.1}
            value={route.lineWidth}
            onChange={(lineWidth) => set({ route: { ...route, lineWidth } })}
          />
        </Section>
      )}
      {styled.some((id) => id !== "route") && (
        <Section title={t("All texts")}>
          <ColorChoice value={info.color} onChange={(color) => set({ info: { ...info, color } })} />
          <Range
            label={t("Text size")}
            text={`${formatNumber(info.size * 100)} %`}
            min={0.4}
            max={2}
            step={0.05}
            value={info.size}
            onChange={(size) => set({ info: { ...info, size } })}
          />
        </Section>
      )}
      <Section title={t("Align")}>
        <div className="grid grid-cols-6 gap-1.5">
          {tool(
            onImage ? t("Left edge of the image") : t("Align left edges"),
            AlignStartVertical,
            () => onAlign("left"),
          )}
          {tool(
            onImage ? t("Centre horizontally on the image") : t("Align centres horizontally"),
            AlignCenterVertical,
            () => onAlign("centre"),
          )}
          {tool(
            onImage ? t("Right edge of the image") : t("Align right edges"),
            AlignEndVertical,
            () => onAlign("right"),
          )}
          {tool(
            onImage ? t("Top edge of the image") : t("Align top edges"),
            AlignStartHorizontal,
            () => onAlign("top"),
          )}
          {tool(
            onImage ? t("Centre vertically on the image") : t("Align centres vertically"),
            AlignCenterHorizontal,
            () => onAlign("middle"),
          )}
          {tool(
            onImage ? t("Bottom edge of the image") : t("Align bottom edges"),
            AlignEndHorizontal,
            () => onAlign("bottom"),
          )}
        </div>
        <div className="grid grid-cols-2 gap-1.5">
          {tool(t("Equal space horizontally"), AlignHorizontalSpaceAround, () =>
            onDistribute("horizontal"),
          )}
          {tool(t("Equal space vertically"), AlignVerticalSpaceAround, () =>
            onDistribute("vertical"),
          )}
          <Button
            variant="outline"
            className="h-auto min-h-10 rounded-xl px-1.5 leading-tight whitespace-normal"
            disabled={selected.length < 2 || (units.length === 1 && isGrouped)}
            onClick={onGroup}
          >
            {t("Group")}
          </Button>
          <Button
            variant="outline"
            className="h-auto min-h-10 rounded-xl px-1.5 leading-tight whitespace-normal"
            disabled={!isGrouped}
            onClick={onUngroup}
          >
            {t("Ungroup")}
          </Button>
        </div>
      </Section>
      <div className="grid gap-2.5">
        <Tick
          label={t("Show the grid and snap to it")}
          isOn={grid.show}
          onChange={(show) => set({ grid: { ...grid, show } })}
        />
        {grid.show && (
          <>
            <Select
              value={String(grid.divisions)}
              onValueChange={(v) => set({ grid: { ...grid, divisions: Number(v) } })}
            >
              <SelectTrigger
                className="w-full rounded-[13px] data-[size=default]:h-10"
                aria-label={t("Grid size")}
              >
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                {GRID_DIVISIONS.map((n) => (
                  <SelectItem key={n} value={String(n)}>
                    {t("{{count}} squares across", { count: n })}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
            <p className="text-[13px] text-muted-foreground">
              {t("Hold Option (⌥) while dragging to place freely.")}
            </p>
          </>
        )}
      </div>
      <button
        type="button"
        className="w-fit rounded-sm text-sm font-medium text-primary outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={onReset}
      >
        {t("Reset positions")}
      </button>
    </SectionCard>
  );
}
