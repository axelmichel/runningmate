import { useState } from "react";

import type { User } from "@/bindings/User";
import type { ZoneMethod } from "@/bindings/ZoneMethod";
import type { ZonesPreview } from "@/bindings/ZonesPreview";
import { RadioRows } from "@/components/form-parts";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { SectionHead } from "@/features/calendar/section";
import { ZONE_COLORS } from "@/features/detail/zone-gradient";
import { t, tk } from "@/i18n";

import type { Details } from "./use-user";
import { ZoneBoundsDialog } from "./zone-bounds-dialog";
import { zoneRanges } from "./zones";

const METHODS: { value: ZoneMethod; label: string; detail: string }[] = [
  {
    value: "percentMax",
    label: tk("Percent of maximum heart rate"),
    detail: tk("60, 70, 80, 90 and 100 %"),
  },
  { value: "karvonen", label: tk("Karvonen"), detail: tk("Counts with your resting heart rate") },
  { value: "custom", label: tk("Own limits"), detail: tk("For example from a performance test") },
];

/** What the zones shown are calculated from. */
function notes({ zoneMethod, zones }: User, { range, resting }: ZonesPreview): string[] {
  const start =
    zones && zoneMethod !== "karvonen" && zones.floor < range.min
      ? [t("Zone 1 ends below your minimum heart rate, so it only starts at its end.")]
      : [];
  switch (zoneMethod) {
    case "custom":
      return [
        t(
          "Zone 1 starts at your minimum heart rate. Your limits are kept when you change the method.",
        ),
        ...start,
      ];
    case "percentMax":
      return [
        t("Calculated from a maximum heart rate of {{bpm}} bpm. Zone 1 starts at the minimum.", {
          bpm: range.max,
        }),
        ...start,
      ];
    case "karvonen":
      return [
        resting.source === "appleHealth"
          ? t("Calculated with your last resting heart rate from Apple Health, {{bpm}} bpm.", {
              bpm: resting.bpm,
            })
          : t(
              "Calculated with a resting heart rate of {{bpm}} bpm: no usable one from Apple Health.",
              {
                bpm: resting.bpm,
              },
            ),
        t(
          "Zone 1 starts at 50 % of the range up to the maximum of {{bpm}} bpm; the minimum isn't used.",
          {
            bpm: range.max,
          },
        ),
      ];
  }
}

function Zones({ zones }: { zones: NonNullable<User["zones"]> }) {
  const ranges = zoneRanges(zones.floor, zones.upper);
  return (
    <Card
      role="group"
      aria-label={t("Your zones")}
      className="gap-2.5 rounded-[18px] px-4 pt-[18px] pb-1.5"
    >
      <div aria-hidden className="flex gap-[3px]">
        {ranges.map(([lower, upper], i) => (
          <span
            key={i}
            className="h-3 rounded-[4px]"
            style={{ flex: `${upper - lower + 1} 1 0`, background: ZONE_COLORS[i] }}
          />
        ))}
      </div>
      <div className="divide-y">
        {ranges.map(([lower, upper], i) => (
          <div key={i} className="flex min-h-[52px] items-center gap-2.5 text-base">
            <span
              aria-hidden
              className="size-3 shrink-0 rounded-[4px]"
              style={{ background: ZONE_COLORS[i] }}
            />
            <span className="flex-1 font-medium">{t("Zone {{zone}}", { zone: i + 1 })}</span>
            <span data-private className="font-semibold tabular-nums">
              {lower}–{upper} <span className="text-xs font-medium">{t("bpm")}</span>
            </span>
          </div>
        ))}
      </div>
    </Card>
  );
}

/** The zones in effect and how they are set. */
export function ZonesSection({
  user,
  preview,
  onSave,
}: {
  user: User | null;
  /** Of what is saved. */
  preview: ZonesPreview | undefined;
  onSave: (change: Partial<Details>) => void;
}) {
  const [isEditing, setEditing] = useState(false);
  // A new user has own limits without any: nothing was chosen yet.
  const zones = user?.zones ?? null;
  const method = zones && user ? user.zoneMethod : null;

  return (
    <>
      <SectionHead title={t("Heart rate zones")} />
      {zones ? (
        <Zones zones={zones} />
      ) : (
        <Card className="rounded-[18px] px-4 py-3.5 text-muted-foreground">
          {t("No zones yet. Choose how they are set; until then no time in zones is shown.")}
        </Card>
      )}
      <SectionHead title={t("Method")} />
      <Card className="rounded-[18px] px-4 py-0">
        <RadioRows
          label={t("Method")}
          options={METHODS.map(({ value, label, detail }) => ({
            value,
            label: t(label),
            detail: t(detail),
          }))}
          value={method}
          onChange={(next) => {
            // Without limits there is nothing to change to yet.
            if (next === "custom" && !user?.customZones) setEditing(true);
            else onSave({ zoneMethod: next });
          }}
        />
      </Card>
      {method === "custom" && (
        <Button
          size="xl"
          variant="outline"
          disabled={!preview}
          className="justify-self-start text-sm"
          onClick={() => setEditing(true)}
        >
          {t("Change limits…")}
        </Button>
      )}
      {user && zones && preview && (
        <div className="grid gap-1 text-[13px] leading-[19px] text-muted-foreground">
          {notes(user, preview).map((note) => (
            <p key={note}>{note}</p>
          ))}
        </div>
      )}
      {isEditing && preview && (
        <ZoneBoundsDialog
          user={user}
          preview={preview}
          onClose={() => setEditing(false)}
          onSave={(customZones) => onSave({ zoneMethod: "custom", customZones })}
        />
      )}
    </>
  );
}
