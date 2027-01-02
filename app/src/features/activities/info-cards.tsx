import type { ActivitySummary } from "@/bindings/ActivitySummary";
import { StatCard } from "@/components/stat-card";
import { totalDistance, totalTime } from "@/features/calendar/period-texts";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";

/** What the activities of the list add up to, counted as in the other views. */
export function InfoCards({
  summary,
  isFiltered,
}: {
  /** `undefined` until it is known. */
  summary?: ActivitySummary;
  isFiltered: boolean;
}) {
  return (
    <div className="grid grid-cols-4 gap-3.5">
      <StatCard
        label={t("Activities")}
        value={formatNumber(summary?.count)}
        hint={isFiltered ? t("with this filter") : undefined}
      />
      <StatCard
        label={t("Distance")}
        value={summary ? `${totalDistance(summary.distance * 1000)} km` : "–"}
      />
      <StatCard
        label={t("Time")}
        value={summary ? `${totalTime(summary.movingTime)} ${t("h")}` : "–"}
        hint={t("in motion")}
      />
      <StatCard
        label={t("Elevation")}
        value={summary ? `${formatNumber(summary.elevationGain)} m` : "–"}
      />
    </div>
  );
}
