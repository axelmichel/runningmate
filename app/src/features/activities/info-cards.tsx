import type { ActivitySummary } from "@/bindings/ActivitySummary";
import { StatCard } from "@/components/stat-card";
import { t } from "@/i18n";
import { formatHours, formatNumber } from "@/lib/format";

export function InfoCards({ summary }: { summary: ActivitySummary | undefined }) {
  const items = [
    { label: t("Activities"), value: formatNumber(summary?.count) },
    { label: t("Distance"), value: `${formatNumber(summary?.distance, 2)} km` },
    { label: t("Duration"), value: summary ? formatHours(summary.duration) : "–" },
    { label: t("Elevation"), value: `${formatNumber(summary?.elevationGain)} m` },
  ];
  return (
    <div className="grid grid-cols-4 gap-3.5">
      {items.map((item) => (
        <StatCard key={item.label} {...item} />
      ))}
    </div>
  );
}
