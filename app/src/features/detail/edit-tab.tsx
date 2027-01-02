import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState, type ReactNode } from "react";
import { toast } from "sonner";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import type { ActivityUpdate } from "@/bindings/ActivityUpdate";
import { WideColumns } from "@/components/page";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { RadioGroup, RadioGroupItem } from "@/components/ui/radio-group";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Textarea } from "@/components/ui/textarea";
import { invalidateGoals } from "@/features/goals/goal-math";
import { invalidateTraining } from "@/features/training/training-math";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber, parseDuration } from "@/lib/format";
import { cn } from "@/lib/utils";

import { ActivityActionsCard } from "./activity-actions";
import { MediaGallery } from "./media-gallery";
import { SectionCard } from "./section-card";
import { useUnsavedChanges } from "./use-unsaved-guard";

/** Unix timestamp → `datetime-local` input value in local time. */
function toLocalInput(timestamp: number | null): string {
  if (timestamp == null) return "";
  const d = new Date(timestamp * 1000);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function durationText(seconds: number | null): string {
  if (seconds == null) return "";
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${Math.floor(seconds / 3600)}:${pad(Math.floor((seconds % 3600) / 60))}:${pad(seconds % 60)}`;
}

function EquipmentPicker({ activity }: { activity: ActivityDetail }) {
  const queryClient = useQueryClient();
  const kind = activity.viewMode === "Cycling" ? "bike" : "shoe";
  const { data: equipment = [] } = useQuery({
    queryKey: ["equipment", kind],
    queryFn: () => api.listEquipment(kind),
  });
  const assign = useMutation({
    mutationFn: (id: number | null) => api.setActivityEquipment(activity.id, id),
    onSuccess: (updated) => {
      queryClient.setQueryData(["activity", activity.id], updated);
      queryClient.invalidateQueries({ queryKey: ["equipment", kind] });
    },
    onError: (error) =>
      toast.error(
        kind === "bike"
          ? t("Could not change bike: {{error}}", { error: String(error) })
          : t("Could not change shoes: {{error}}", { error: String(error) }),
      ),
  });
  // Retired items stay listed only while they're assigned to this activity.
  const options = equipment.filter((e) => e.inUse || e.id === activity.equipment?.id);
  const none = kind === "bike" ? t("No bike") : t("No shoes");
  return (
    <SectionCard title={kind === "bike" ? t("Bike") : t("Shoes")} className="gap-2 pb-0">
      <RadioGroup
        className="gap-0"
        value={String(activity.equipment?.id ?? "none")}
        onValueChange={(value) => assign.mutate(value === "none" ? null : Number(value))}
        disabled={assign.isPending}
      >
        {[
          ...options.map(({ id, name, distance }) => ({
            id: String(id),
            name,
            distance: `${formatNumber(distance)} km`,
          })),
          { id: "none", name: none, distance: null },
        ].map(({ id, name, distance }) => (
          <Label
            key={id}
            className="flex min-h-14 cursor-pointer items-center gap-3 border-t text-[15px]"
          >
            <span className="min-w-0 flex-1">{name}</span>
            {distance && (
              <span className="font-normal text-muted-foreground tabular-nums">{distance}</span>
            )}
            <RadioGroupItem value={id} className="size-[22px]" />
          </Label>
        ))}
      </RadioGroup>
    </SectionCard>
  );
}

/** A field with its label above and the unit beside that. */
function Field({
  htmlFor,
  label,
  unit,
  children,
}: {
  htmlFor: string;
  label: string;
  unit?: string;
  children: ReactNode;
}) {
  return (
    <div className="grid gap-[7px]">
      <Label htmlFor={htmlFor} className="gap-1">
        {label}
        {unit && <span className="font-normal text-muted-foreground">{unit}</span>}
      </Label>
      {children}
    </div>
  );
}

/** A corrected effect score can be each of these. */
const SCORES = Array.from({ length: 12 }, (_, i) => String(i + 1));

const FIELD = "h-11 rounded-[13px] px-3 text-[15px] md:text-[15px]";

/** The fields of the form with what is saved for the activity. */
function savedFields(activity: ActivityDetail) {
  return {
    title: activity.title ?? "",
    comment: activity.comment ?? "",
    typeDetail: activity.typeDetail ?? "",
    date: toLocalInput(activity.date),
    duration: durationText(activity.duration),
    distance: activity.distance?.toString() ?? "",
    elevation: activity.elevationGain?.toString() ?? "",
    /** Empty for the calculated one. */
    effectScore: activity.effectScore?.toString() ?? "",
  };
}
type Fields = ReturnType<typeof savedFields>;

/** What is saved for these fields; `null` while one of them can't be. */
function updateOf(id: number, fields: Fields): ActivityUpdate | null {
  const title = fields.title.trim();
  const duration = parseDuration(fields.duration);
  const distance = Number(fields.distance);
  const elevationGain = Number(fields.elevation);
  const date = fields.date ? Math.floor(new Date(fields.date).getTime() / 1000) : null;
  if (title === "" || duration == null || date == null) return null;
  if (!(distance >= 0 && elevationGain >= 0)) return null;
  const { comment, typeDetail, effectScore } = fields;
  return {
    id,
    title,
    comment,
    typeDetail: typeDetail || null,
    date,
    duration,
    distance,
    elevationGain,
    effectScore: effectScore ? Number(effectScore) : null,
  };
}

/** Edit page. Every field shown here is saved. */
export function EditTab({
  activity,
  onClose,
  onDelete,
}: {
  activity: ActivityDetail;
  /** Once saved, and to drop what was edited. */
  onClose: () => void;
  onDelete: () => void;
}) {
  const queryClient = useQueryClient();
  const { data: typeDetails = [] } = useQuery({
    queryKey: ["typeDetails", activity.viewMode],
    queryFn: () => api.activityTypeDetails(activity.viewMode),
  });
  const { data: score } = useQuery({
    queryKey: ["effectScore", activity.id],
    queryFn: () => api.activityEffectScore(activity.id),
  });
  // Only what was edited is kept here: the rest follows the activity, which may change meanwhile
  // (read again from its file, or saved in another window).
  const [edits, setEdits] = useState<Partial<Fields>>({});
  const saved = savedFields(activity);
  const form = { ...saved, ...edits };
  const valid = updateOf(activity.id, form) !== null;

  const save = useMutation({
    mutationFn: async () => {
      // Only what was edited replaces what is saved by now, such as from another window.
      const latest = savedFields(await api.getActivity(activity.id));
      const update = updateOf(activity.id, { ...latest, ...edits });
      if (!update) throw new Error("invalid form");
      return api.updateActivity(update);
    },
    onSuccess: (updated) => {
      queryClient.setQueryData(["activity", activity.id], updated);
      queryClient.invalidateQueries({ queryKey: ["activities"] });
      invalidateGoals(queryClient);
      invalidateTraining(queryClient);
      toast.success(t("Activity saved"));
      onClose();
    },
    onError: (error) => toast.error(t("Could not save: {{error}}", { error: String(error) })),
  });

  const dirty = (Object.keys(edits) as (keyof Fields)[]).some((k) => edits[k] !== saved[k]);
  useUnsavedChanges(dirty, () =>
    valid ? save.mutateAsync() : Promise.reject(new Error("invalid form")),
  );

  const edit = (key: keyof Fields, value: string) => {
    const next = { ...edits, [key]: value };
    // Typed back to what is saved, it is no edit.
    if (value === saved[key]) delete next[key];
    setEdits(next);
  };
  const set = (key: keyof Fields) => (event: { target: { value: string } }) =>
    edit(key, event.target.value);

  return (
    <WideColumns
      wide={
        <>
          <Card className="rounded-[18px] px-[18px] py-[18px]">
            <form
              className="grid grid-cols-2 gap-4"
              onSubmit={(event) => {
                event.preventDefault();
                if (valid) save.mutate();
              }}
            >
              <div className="col-span-2 grid gap-4">
                <Field htmlFor="title" label={t("Title")}>
                  <Input
                    data-private
                    id="title"
                    className={FIELD}
                    value={form.title}
                    onChange={set("title")}
                    aria-invalid={form.title.trim() === ""}
                  />
                </Field>
                <Field htmlFor="comment" label={t("Comment")}>
                  <Textarea
                    data-private
                    id="comment"
                    className="min-h-[92px] rounded-[13px] px-3 py-2.5 text-[15px] md:text-[15px]"
                    value={form.comment}
                    onChange={set("comment")}
                  />
                </Field>
              </div>
              <Field htmlFor="type" label={t("Type")}>
                <Select
                  value={form.typeDetail || "default"}
                  onValueChange={(v) => edit("typeDetail", v === "default" ? "" : v)}
                >
                  <SelectTrigger id="type" className={cn(FIELD, "w-full data-[size=default]:h-11")}>
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    <SelectItem value="default">{t(activity.activityType ?? "Default")}</SelectItem>
                    {typeDetails.map((detail) => (
                      <SelectItem key={detail} value={detail}>
                        {t(detail)}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </Field>
              <Field htmlFor="date" label={t("Start")}>
                <Input
                  id="date"
                  type="datetime-local"
                  className={FIELD}
                  value={form.date}
                  onChange={set("date")}
                />
              </Field>
              <Field htmlFor="duration" label={t("Duration")} unit="h:mm:ss">
                <Input
                  data-private
                  id="duration"
                  className={FIELD}
                  value={form.duration}
                  onChange={set("duration")}
                  aria-invalid={parseDuration(form.duration) == null}
                />
              </Field>
              <Field htmlFor="distance" label={t("Distance")} unit="km">
                <Input
                  id="distance"
                  type="number"
                  min={0}
                  step="0.01"
                  className={FIELD}
                  value={form.distance}
                  onChange={set("distance")}
                />
              </Field>
              <Field htmlFor="elevation" label={t("Elevation")} unit="m">
                <Input
                  id="elevation"
                  type="number"
                  min={0}
                  step="1"
                  className={FIELD}
                  value={form.elevation}
                  onChange={set("elevation")}
                />
              </Field>
              <Field htmlFor="effect-score" label={t("Effect score")}>
                <Select
                  value={form.effectScore || "calculated"}
                  onValueChange={(v) => edit("effectScore", v === "calculated" ? "" : v)}
                >
                  <SelectTrigger
                    id="effect-score"
                    className={cn(FIELD, "w-full data-[size=default]:h-11")}
                  >
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    <SelectItem value="calculated">
                      {score
                        ? t("Calculated ({{score}})", { score: score.calculated })
                        : t("Calculated")}
                    </SelectItem>
                    {SCORES.map((value) => (
                      <SelectItem key={value} value={value}>
                        {value}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </Field>
              <p className="col-span-2 text-[13px] leading-[19px] text-muted-foreground">
                {t(
                  "Distance, duration and elevation only change what is noted here, not the recording. The route itself is corrected under “Fix”.",
                )}
              </p>
              <div className="col-span-2 flex gap-2">
                <Button type="submit" size="xl" disabled={!valid || save.isPending}>
                  {t("Save")}
                </Button>
                <Button type="button" variant="outline" size="xl" onClick={onClose}>
                  {t("Cancel")}
                </Button>
              </div>
            </form>
          </Card>
          {/* Outside the form: its buttons would otherwise submit it. */}
          <MediaGallery activityId={activity.id} />
        </>
      }
      side={
        <>
          {activity.viewMode !== "All" && <EquipmentPicker activity={activity} />}
          <p className="text-[13px] leading-[19px] text-muted-foreground">
            {activity.viewMode === "All"
              ? t("Photos and videos are changed right away.")
              : activity.viewMode === "Cycling"
                ? t(
                    "Bike, photos and videos are changed right away. The distance moves to the new bike.",
                  )
                : t(
                    "Shoes, photos and videos are changed right away. The distance moves to the new pair.",
                  )}
          </p>
          <ActivityActionsCard id={activity.id} onDelete={onDelete} />
        </>
      }
    />
  );
}
