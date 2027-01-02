import { useMutation, useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import type { SegmentRow } from "@/bindings/SegmentRow";
import type { ViewMode } from "@/bindings/ViewMode";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import {
  Table,
  TableBody,
  TableCell,
  TableFooter,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { clock } from "@/features/calendar/period-texts";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatMinSec, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { useRecomputed } from "./fix-math";
import { splitEdits, type SplitChange } from "./sample-fix-math";
import { barsOf, formatTempo, restOf, splitName, tempoOf, timeOf, type Bar } from "./splits";
import { useUnsavedChanges } from "./use-unsaved-guard";

type Field = keyof SplitChange;
/** Entered texts per split index. */
type Draft = Record<number, Partial<Record<Field, string>>>;

/** Shown (and entered) value of a split: bpm, or steps per minute of both feet. */
function shown(segment: SegmentRow, field: Field): number | null {
  if (field === "heartRate") return segment.heartRate || null;
  return segment.steps ? segment.steps * 2 : null;
}

/** The splits whose entered values differ from the shown ones. */
function changes(segments: SegmentRow[], draft: Draft): Record<number, SplitChange> {
  const out: Record<number, SplitChange> = {};
  for (const segment of segments) {
    for (const field of ["heartRate", "steps"] as const) {
      const text = draft[segment.index]?.[field];
      const current = shown(segment, field);
      if (text === undefined || current === null) continue;
      const value = Number(text);
      if (text.trim() === "" || !(value > 0) || value === Math.round(current)) continue;
      out[segment.index] = { ...out[segment.index], [field]: value };
    }
  }
  return out;
}

/** The longer the faster; the fastest of all in a colour of its own. */
function TempoBar({ share, isFastest }: Bar) {
  return (
    <div aria-hidden className="h-3 rounded-[3px] bg-muted">
      <div
        className={cn("h-full rounded-[3px]", isFastest ? "bg-(--pass)" : "bg-primary")}
        style={{ width: `${share * 100}%` }}
      />
    </div>
  );
}

/** "250 W"; a value of 0 is one that wasn't recorded. */
const withUnit = (value: number | null | undefined, unit: string) =>
  value ? `${formatNumber(value)} ${unit}` : "–";

/**
 * The kilometers of an activity (5 km each for rides), the `activity_details` rows. Heart rate and
 * steps can be corrected: the samples of a kilometer are shifted to the entered average and the
 * activity recomputed, so the change also holds after a re-import.
 */
export function SegmentsTab({ activityId, view }: { activityId: number; view: ViewMode }) {
  const { data: segments = [] } = useQuery({
    queryKey: ["segments", activityId],
    queryFn: () => api.activitySegments(activityId),
  });
  const { data: activity } = useQuery({
    queryKey: ["activity", activityId],
    queryFn: () => api.getActivity(activityId),
  });
  const [draft, setDraft] = useState<Draft | null>(null);
  const recomputed = useRecomputed(activityId);
  const changed = draft ? changes(segments, draft) : {};
  const edits = splitEdits(segments, changed);
  const save = useMutation({
    mutationFn: () => api.applySampleFix(activityId, edits),
    onSuccess: () => {
      setDraft(null);
      recomputed(t("Kilometers corrected, activity recomputed"));
    },
    onError: (e) => toast.error(t("Could not save: {{error}}", { error: String(e) })),
  });
  useUnsavedChanges(edits.length > 0, () => save.mutateAsync());

  const isRide = view === "Cycling";
  const isEditable = segments.some((s) => s.start != null && (s.heartRate || s.steps));
  const bars = barsOf(segments, view);
  const value = (segment: SegmentRow, field: Field) => {
    const current = shown(segment, field);
    if (!draft || current === null || segment.start == null) return formatNumber(current);
    const text = draft[segment.index]?.[field] ?? String(Math.round(current));
    return (
      <Input
        type="number"
        min={1}
        aria-label={`${field === "heartRate" ? t("Heart rate") : t("Steps/min")} ${splitName(segment, view)}`}
        className="h-[38px] w-[74px] rounded-xl tabular-nums"
        value={text}
        onChange={(e) =>
          setDraft({
            ...draft,
            [segment.index]: { ...draft[segment.index], [field]: e.target.value },
          })
        }
      />
    );
  };

  if (segments.length === 0) {
    return <p className="text-sm text-muted-foreground">{t("No kilometers for this activity.")}</p>;
  }
  return (
    <div className="grid gap-[18px]">
      <div className="flex min-h-11 flex-wrap items-center justify-end gap-2">
        <p className="mr-auto text-[13px] text-muted-foreground">
          {isRide
            ? t("Speed in kilometers per hour, over 5 km each.")
            : t("Pace in minutes per kilometer.")}
        </p>
        {draft ? (
          <>
            <Button variant="outline" size="xl" onClick={() => setDraft(null)}>
              {t("Cancel")}
            </Button>
            <Button
              size="xl"
              disabled={edits.length === 0 || save.isPending}
              onClick={() => save.mutate()}
            >
              {save.isPending ? t("Saving…") : t("Save and recompute")}
            </Button>
          </>
        ) : (
          isEditable && (
            <Button variant="outline" size="xl" onClick={() => setDraft({})}>
              {isRide ? t("Correct heart rate") : t("Correct heart rate and steps")}
            </Button>
          )
        )}
      </div>
      {draft && (
        <p className="rounded-[18px] bg-muted px-4 py-3 text-sm">
          {isRide
            ? t("Enter the average that 5 km should have.")
            : t("Enter the average a kilometer should have.")}{" "}
          {t(
            "The recorded values are shifted to match. “Reset to original” under Fix undoes this, along with all other fixes.",
          )}
        </p>
      )}
      <Card className="rounded-[18px] py-0">
        <Table className="text-[15px] tabular-nums [&_td]:px-4 [&_th]:h-11 [&_th]:px-4 [&_th]:text-[13px] [&_th]:font-normal [&_th]:text-muted-foreground">
          <TableHeader>
            <TableRow>
              <TableHead>{t("km")}</TableHead>
              <TableHead>{t("Time")}</TableHead>
              <TableHead colSpan={2}>{isRide ? t("km/h") : t("Pace")}</TableHead>
              {!isRide && <TableHead title={t("Grade-adjusted pace")}>{t("GAP")}</TableHead>}
              <TableHead>{t("Heart rate")}</TableHead>
              <TableHead>{t("Power")}</TableHead>
              {!isRide && <TableHead>{t("Steps/min")}</TableHead>}
              <TableHead className="text-right">{t("Elevation")}</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {segments.map((segment, i) => {
              const rest = restOf(segment, view);
              const bar = bars[i];
              return (
                <TableRow key={segment.index} className="h-[53px]">
                  <TableCell className="py-0 leading-[18px]">
                    <span className="font-semibold">{splitName(segment, view)}</span>
                    {rest !== null && (
                      <span className="block text-xs text-muted-foreground">
                        {formatNumber(rest, 2)} km
                      </span>
                    )}
                  </TableCell>
                  <TableCell>{timeOf(segment)}</TableCell>
                  <TableCell className="w-1/3 min-w-28">{bar && <TempoBar {...bar} />}</TableCell>
                  <TableCell className="font-semibold">
                    {formatTempo(tempoOf(segment, view), view)}
                  </TableCell>
                  {!isRide && <TableCell>{formatTempo(segment.gap, view)}</TableCell>}
                  <TableCell className="py-0">{value(segment, "heartRate")}</TableCell>
                  <TableCell>{withUnit(segment.power, "W")}</TableCell>
                  {!isRide && <TableCell className="py-0">{value(segment, "steps")}</TableCell>}
                  <TableCell className="text-right">
                    {`${formatNumber(segment.elevationGain)} m`}
                  </TableCell>
                </TableRow>
              );
            })}
          </TableBody>
          {/* What the activity has as a whole, not the average of the rows. */}
          {activity && (
            <TableFooter className="bg-muted font-semibold">
              <TableRow className="h-[53px]">
                <TableCell>{formatNumber(activity.distance, 2)}</TableCell>
                <TableCell>{activity.duration === null ? "–" : clock(activity.duration)}</TableCell>
                <TableCell />
                <TableCell>
                  {isRide ? formatNumber(activity.avgSpeed, 1) : formatMinSec(activity.avgPace)}
                </TableCell>
                {!isRide && <TableCell>{formatMinSec(activity.avgGap)}</TableCell>}
                <TableCell>{formatNumber(activity.avgHeartRate || null)}</TableCell>
                <TableCell>{withUnit(activity.avgPower, "W")}</TableCell>
                {!isRide && <TableCell>{formatNumber(activity.avgSteps || null)}</TableCell>}
                <TableCell className="text-right">
                  {`${formatNumber(activity.elevationGain)} m`}
                </TableCell>
              </TableRow>
            </TableFooter>
          )}
        </Table>
      </Card>
    </div>
  );
}
