import { useQuery } from "@tanstack/react-query";

import { Badge } from "@/components/ui/badge";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { SectionCard } from "./section-card";
import { basisNotes, effectDescription, effectLabel, formatRecovery } from "./training-effect";

/** A training effect 0–5 as five steps filled up to the value, with its wording. */
function EffectScale({ title, value }: { title: string; value: number }) {
  return (
    <div className="min-w-0">
      <div className="text-[13px] text-muted-foreground">{title}</div>
      <div className="text-[30px] leading-10 font-semibold tabular-nums">
        {formatNumber(value, 1)}
      </div>
      <div className="text-sm font-medium">{effectLabel(value)}</div>
      <div
        className="mt-2 flex gap-[3px]"
        role="meter"
        aria-valuemin={0}
        aria-valuemax={5}
        aria-valuenow={value}
        aria-label={title}
      >
        {Array.from({ length: 5 }, (_, i) => (
          <span key={i} className="h-2 flex-1 overflow-hidden rounded-full bg-muted">
            <span
              className="block h-full bg-primary"
              style={{ width: `${Math.min(1, Math.max(0, value - i)) * 100}%` }}
            />
          </span>
        ))}
      </div>
    </div>
  );
}

function Figure({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <div className="text-[13px] text-muted-foreground">{label}</div>
      <div className="text-[17px] leading-6 font-semibold tabular-nums">{value}</div>
    </div>
  );
}

/** Twelve rising bars, filled up to the score. */
function EffectMeter({ score }: { score: number }) {
  return (
    <div
      className="flex h-16 items-end gap-[3px]"
      role="meter"
      aria-valuemin={1}
      aria-valuemax={12}
      aria-valuenow={score}
      aria-label={t("Effect score")}
    >
      {Array.from({ length: 12 }, (_, i) => (
        <span
          key={i}
          className={cn("w-[9px] rounded-[3px]", i < score ? "bg-primary" : "bg-muted")}
          style={{ height: `${25 + (i / 11) * 75}%` }}
        />
      ))}
    </div>
  );
}

/** The training effect (EPOC) and what it is based on, and the 1–12 effect score below it. */
export function EffectCard({ activityId }: { activityId: number }) {
  const { data: effect } = useQuery({
    queryKey: ["trainingEffect", activityId],
    queryFn: () => api.activityTrainingEffect(activityId),
  });
  const { data: score } = useQuery({
    queryKey: ["effectScore", activityId],
    queryFn: () => api.activityEffectScore(activityId),
  });
  return (
    <SectionCard title={t("Training effect")}>
      {effect === null && (
        <p className="text-sm text-muted-foreground">
          {t("No heart rate recorded, so there is no training effect.")}
        </p>
      )}
      {effect && (
        <>
          <div className="grid grid-cols-2 gap-5">
            <EffectScale title={t("Aerobic")} value={effect.aerobic} />
            <EffectScale title={t("Anaerobic")} value={effect.anaerobic} />
          </div>
          <div className="grid grid-cols-2 gap-5 border-t pt-3">
            <Figure label={t("Recovery time")} value={formatRecovery(effect.recoveryHours)} />
            <Figure
              label={t("Peak EPOC")}
              value={t("{{value}} ml/kg", { value: formatNumber(effect.peakEpoc) })}
            />
          </div>
          <ul className="grid gap-0.5 text-xs text-muted-foreground">
            {basisNotes(effect).map((note) => (
              <li key={note}>{note}</li>
            ))}
          </ul>
        </>
      )}
      {score && (
        <div className="grid gap-2 border-t pt-4 text-sm">
          <div className="flex items-end gap-4">
            <EffectMeter score={score.score} />
            <div>
              <div className="flex items-center gap-2 text-[13px] text-muted-foreground">
                {t("Effect score")}
                {score.edited && <Badge variant="secondary">{t("Edited")}</Badge>}
              </div>
              <div className="text-[30px] leading-9 font-semibold tabular-nums">
                {score.score}
                <span className="text-base text-muted-foreground"> / 12</span>
              </div>
            </div>
          </div>
          <p>{effectDescription(score.score)}</p>
          <p className="text-muted-foreground">
            {t("To fully recover you should rest for {{time}}.", {
              time: formatRecovery(score.recoveryHours),
            })}
          </p>
        </div>
      )}
    </SectionCard>
  );
}
