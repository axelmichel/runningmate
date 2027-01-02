import { useQuery } from "@tanstack/react-query";

import { StatCard } from "@/components/stat-card";
import { FORM_SCALE, changeOf, formPercent, segmentOf, shareOf } from "@/features/health/scales";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { periodStart, queryEnd } from "./dashboard";

/** Fitness and form at the end of the four weeks up to `moment`. */
export function FitnessAndForm({ moment, onHealth }: { moment: Date; onHealth: () => void }) {
  const from = periodStart(moment);
  const to = queryEnd(moment);
  const { data: report } = useQuery({
    queryKey: ["health", from, to],
    queryFn: () => api.healthReport(from, to),
  });

  // As on the Fitness page: fitness against the personal best, form against fitness.
  const latest = report?.fitness.at(-1);
  const first = report?.fitness.at(0);
  const peak = report?.fitnessPeak ?? null;
  const fitnessShare = latest && peak ? shareOf(latest.fitness, peak.fitness) : null;
  const change =
    latest && first && first !== latest ? changeOf(first.fitness, latest.fitness) : null;
  // Rounded first, so a small drop doesn't show as "-0 %".
  const fitnessChange = change === null ? null : Math.round(change) || 0;
  const formShare = latest ? formPercent(latest.form, latest.fitness) : null;

  return (
    <div className="grid grid-cols-2 gap-2">
      <StatCard
        label={t("Fitness")}
        value={fitnessShare === null ? "–" : `${formatNumber(fitnessShare)} %`}
        hint={
          fitnessShare === null
            ? undefined
            : [
                t("of your best"),
                fitnessChange !== null &&
                  t("{{change}} % in 4 weeks", {
                    change: `${fitnessChange > 0 ? "+" : ""}${formatNumber(fitnessChange)}`,
                  }),
              ]
                .filter(Boolean)
                .join(" · ")
        }
        onClick={onHealth}
      />
      <StatCard
        label={t("Form")}
        value={formShare === null ? "–" : `${formatNumber(formShare)} %`}
        hint={formShare === null ? undefined : t(segmentOf(FORM_SCALE, formShare).label)}
        onClick={onHealth}
      />
    </div>
  );
}
