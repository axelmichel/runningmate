import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import type { TrackPoint } from "@/bindings/TrackPoint";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Slider } from "@/components/ui/slider";
import {
  formatGrade,
  formatSegmentDistance,
  invalidateSegments,
  isLongEnough,
  selectionStats,
} from "@/features/segments/segment-math";
import { SegmentProfile } from "@/features/segments/segment-profile";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { SectionCard } from "./section-card";

/** Start and end of what is being marked, km. */
export type Selection = { start: number | null; end: number | null };

function Figure({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <div className="text-[13px] leading-[18px] text-muted-foreground">{label}</div>
      <div className="text-[17px] leading-6 font-semibold tabular-nums">{value}</div>
    </div>
  );
}

function Stretch({
  points,
  start,
  end,
  onChange,
}: {
  points: TrackPoint[];
  start: number;
  end: number;
  onChange: (selection: Selection) => void;
}) {
  const { distance, avgGrade, elevationGain } = selectionStats(points, start, end);
  const profile = useMemo(
    () =>
      points
        .filter((p) => p.distance >= start && p.distance <= end)
        .map((p) => ({ distance: (p.distance - start) * 1000, elevation: p.elevation })),
    [points, start, end],
  );
  return (
    <>
      <div className="grid gap-3">
        <div className="flex justify-between text-sm font-semibold tabular-nums">
          <span>
            <span className="font-normal text-muted-foreground">{t("from")}</span>{" "}
            {formatNumber(start, 2)} km
          </span>
          <span>
            <span className="font-normal text-muted-foreground">{t("to")}</span>{" "}
            {formatNumber(end, 2)} km
          </span>
        </div>
        <Slider
          min={0}
          max={points[points.length - 1].distance}
          step={0.01}
          value={[start, end]}
          onValueChange={([a, b]) => onChange({ start: a, end: b })}
          aria-label={t("Start and end")}
          className="[&_[data-slot=slider-range]]:bg-(--selection) [&_[data-slot=slider-thumb]]:size-[22px] [&_[data-slot=slider-thumb]]:border-[5px] [&_[data-slot=slider-thumb]]:border-(--selection)"
        />
      </div>
      <div className="grid grid-cols-3 gap-2">
        <Figure label={t("Length")} value={formatSegmentDistance(distance * 1000)} />
        <Figure label={t("Grade")} value={formatGrade(avgGrade)} />
        <Figure label={t("Elevation gain")} value={`${formatNumber(elevationGain)} m`} />
      </div>
      <SegmentProfile points={profile} offsetKm={start} className="h-32" />
    </>
  );
}

/** What is marked on the map, to move its ends, name and save it. */
export function NewSegmentCard({
  activityId,
  points,
  selection: { start, end },
  onChange,
  onDone,
}: {
  activityId: number;
  points: TrackPoint[];
  selection: Selection;
  onChange: (selection: Selection) => void;
  onDone: () => void;
}) {
  const queryClient = useQueryClient();
  const [title, setTitle] = useState("");
  const isComplete = start !== null && end !== null;
  const isTooShort = isComplete && !isLongEnough(end - start);
  const canSave = isComplete && !isTooShort && title.trim() !== "";
  const create = useMutation({
    mutationFn: () => api.createSegment(activityId, start!, end!, title),
    onSuccess: () => {
      toast.success(t("Segment saved; looking for it in your other activities"));
      invalidateSegments(queryClient);
      onDone();
    },
    onError: (error) =>
      toast.error(t("Could not save the segment: {{error}}", { error: String(error) })),
  });

  return (
    <SectionCard title={t("New segment")}>
      <form
        className="grid gap-4"
        onSubmit={(event) => {
          event.preventDefault();
          if (canSave) create.mutate();
        }}
      >
        {isComplete ? (
          <Stretch points={points} start={start} end={end} onChange={onChange} />
        ) : (
          <p className="text-sm text-muted-foreground">
            {start === null
              ? t("Click on the track where the segment starts.")
              : t("Now click where it ends.")}
          </p>
        )}
        <label className="grid gap-2 text-sm font-semibold">
          {t("Name")}
          <Input
            value={title}
            placeholder={t("For example: Castle hill")}
            className="h-11 rounded-[13px] px-3 font-normal"
            onChange={(event) => setTitle(event.target.value)}
          />
        </label>
        {isTooShort && (
          <p role="status" className="text-sm text-destructive">
            {t("Too short to save: a segment needs at least 100 m.")}
          </p>
        )}
        <div className="flex gap-2">
          <Button type="button" variant="outline" size="xl" onClick={onDone}>
            {t("Cancel")}
          </Button>
          <Button
            type="submit"
            size="xl"
            className="flex-1"
            disabled={!canSave || create.isPending}
          >
            {create.isPending ? t("Saving…") : t("Save")}
          </Button>
        </div>
      </form>
    </SectionCard>
  );
}
