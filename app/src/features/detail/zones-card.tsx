import { useQuery } from "@tanstack/react-query";
import { Fragment } from "react";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import { clock } from "@/features/calendar/period-texts";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { SectionCard } from "./section-card";
import { ZONE_COLORS } from "./zone-gradient";

/** Time in each heart-rate zone, the highest first; the bars are measured by the longest. */
export function ZonesCard({
  activity: { id, avgHeartRate },
}: {
  activity: Pick<ActivityDetail, "id" | "avgHeartRate">;
}) {
  const { data: zones, isPending } = useQuery({
    queryKey: ["zones", id],
    queryFn: () => api.activityHeartRateZones(id),
  });
  const longest = Math.max(1, ...(zones ?? []).map((zone) => zone.seconds));
  return (
    <SectionCard
      title={t("Heart rate zones")}
      aside={
        avgHeartRate
          ? t("average {{value}}", { value: `${formatNumber(avgHeartRate)} ${t("bpm")}` })
          : undefined
      }
    >
      {!isPending && !zones && (
        <p className="text-sm text-muted-foreground">
          {t("Set your heart-rate zones in the user settings to see this.")}
        </p>
      )}
      {zones && (
        <div className="grid grid-cols-[auto_1fr_auto_auto] items-center gap-x-4 gap-y-1.5 text-sm tabular-nums">
          {[...zones].reverse().map(({ zone, minBpm, maxBpm, seconds, percent }) => (
            <Fragment key={zone}>
              <span className="text-[13px] leading-4 font-semibold">
                {t("Zone {{zone}}", { zone })}
                <span data-private className="block text-xs font-normal text-muted-foreground">
                  {minBpm}–{maxBpm}
                </span>
              </span>
              <span className="h-3 overflow-hidden rounded-full bg-muted">
                <span
                  className="block h-full rounded-full"
                  style={{
                    width: `${(seconds / longest) * 100}%`,
                    // A short time stays a dot.
                    minWidth: seconds > 0 ? "0.75rem" : undefined,
                    backgroundColor: ZONE_COLORS[zone - 1],
                  }}
                />
              </span>
              <span className="text-right">{clock(seconds)}</span>
              <span className="text-right font-semibold">{formatNumber(percent)} %</span>
            </Fragment>
          ))}
        </div>
      )}
    </SectionCard>
  );
}
