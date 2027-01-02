import { useQuery } from "@tanstack/react-query";
import { useState } from "react";

import type { ActivitySummary } from "@/bindings/ActivitySummary";
import type { BestPerformance } from "@/bindings/BestPerformance";
import type { ViewMode } from "@/bindings/ViewMode";
import { Card } from "@/components/ui/card";
import { SPORT_COLORS, VIEW_MODES, sportName } from "@/features/activities/view-mode";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { clock, totalDistance, totalTime } from "@/features/calendar/period-texts";
import { formatDate, formatNumber, formatPace } from "@/lib/format";
import { cn } from "@/lib/utils";

import { perWeek, periodStart, yearStart } from "./dashboard";
import { useToday } from "./use-today";

const SPORTS = VIEW_MODES.filter((v) => v.mode !== "All");

function Row({
  label,
  value,
  hint,
  onClick,
}: {
  label: string;
  value: string;
  hint?: string;
  onClick?: () => void;
}) {
  const content = (
    <>
      <span className="text-muted-foreground">{label}</span>
      <span className="font-semibold tabular-nums">{value}</span>
    </>
  );
  const className = "flex min-h-[38px] items-center justify-between gap-3 py-1.5 text-sm";
  return onClick ? (
    <button
      type="button"
      title={hint}
      className={cn(
        className,
        "w-full text-left outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50",
      )}
      onClick={onClick}
    >
      {content}
    </button>
  ) : (
    <div className={className}>{content}</div>
  );
}

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section>
      <h3 className="pt-3 text-[15px] leading-[22px] font-semibold">{title}</h3>
      <div className="grid divide-y">{children}</div>
    </section>
  );
}

/** Activities, distance, time and elevation; `weekly` as averages per week. */
function Totals({ summary, weekly }: { summary?: ActivitySummary; weekly?: boolean }) {
  const s = summary && (weekly ? perWeek(summary) : summary);
  return (
    <>
      <Row label={t("Activities")} value={formatNumber(s?.count, weekly ? 1 : 0)} />
      <Row label={t("Distance")} value={s ? `${totalDistance(s.distance * 1000)} km` : "–"} />
      <Row label={t("Time")} value={s ? `${totalTime(s.movingTime)} ${t("h")}` : "–"} />
      <Row label={t("Elevation")} value={s ? `${formatNumber(s.elevationGain)} m` : "–"} />
    </>
  );
}

/** The fastest segment per distance; "YYYY-MM-DD HH:MM:SS+00:00" start times as stored. */
function records(performances: BestPerformance[]) {
  const best = new Map<number, BestPerformance>();
  for (const p of performances) {
    if (!best.has(p.distance) && p.pace > 0) best.set(p.distance, p);
  }
  return [...best.values()].sort((a, b) => a.distance - b.distance);
}

function recordDate(start: string | null): string {
  if (!start) return "";
  const time = Date.parse(start.replace(" ", "T"));
  return Number.isNaN(time) ? "" : formatDate(time / 1000);
}

/**
 * Strava's profile sidebar for one sport: the last four weeks per week, personal records, and
 * the totals of this year and of all time. They always count up to today.
 */
export function SideStats({
  sport: chosen = "Running",
  onOpen,
}: {
  /** The sport chosen for the page; all of them can't be shown together. */
  sport?: ViewMode;
  onOpen: (id: number) => void;
}) {
  const follow = chosen === "All" ? "Running" : chosen;
  const [sport, setSport] = useState<ViewMode>(follow);
  const [followed, setFollowed] = useState(follow);
  if (followed !== follow) {
    setFollowed(follow);
    setSport(follow);
  }
  const now = useToday();
  const summary = (key: string, minDate?: number) => ({
    queryKey: ["activities", "summary", sport, "statistics", key, minDate],
    queryFn: () => api.activitySummary(sport, minDate === undefined ? {} : { minDate }),
  });
  const recent = useQuery(summary("weeks", periodStart(now)));
  const year = useQuery(summary("year", yearStart(now)));
  const allTime = useQuery(summary("all"));
  const { data: performances } = useQuery({
    queryKey: ["bestPerformances", "top", sport],
    queryFn: () => api.topBestPerformances(sport),
  });
  const best = records(performances ?? []);

  return (
    <Card className="gap-0 rounded-[18px] px-4 pt-3.5 pb-2">
      <div
        role="group"
        aria-label={t("Sport")}
        className="grid grid-cols-3 gap-1 rounded-[13px] bg-muted p-1"
      >
        {SPORTS.map(({ mode, icon: Icon }) => (
          <button
            key={mode}
            type="button"
            aria-label={sportName(mode)}
            title={sportName(mode)}
            aria-pressed={mode === sport}
            className="flex h-9 items-center justify-center rounded-[10px] outline-none focus-visible:ring-3 focus-visible:ring-ring/50 aria-pressed:bg-card"
            style={{ color: SPORT_COLORS[mode] }}
            onClick={() => setSport(mode)}
          >
            <Icon className="size-5" />
          </button>
        ))}
      </div>
      <Section title={t("Last 4 weeks, average per week")}>
        <Totals summary={recent.data} weekly />
      </Section>
      <Section title={t("Personal records")}>
        {best.map((p) => (
          <Row
            key={p.distance}
            label={`${formatNumber(p.distance, p.distance % 1 === 0 ? 0 : 1)} km`}
            value={clock(p.pace * p.distance * 60)}
            hint={[
              sport === "Cycling"
                ? `${formatNumber(60 / p.pace, 1)} km/h`
                : `${formatPace(p.pace)} /km`,
              recordDate(p.startTime),
              t("Fastest stretch of the distance within an activity."),
            ]
              .filter(Boolean)
              .join(" · ")}
            onClick={() => onOpen(p.activityId)}
          />
        ))}
        {performances && best.length === 0 && (
          <p className="py-2 text-sm text-muted-foreground">{t("No records yet.")}</p>
        )}
      </Section>
      <Section title={t("This year")}>
        <Totals summary={year.data} />
      </Section>
      <Section title={t("All time")}>
        <Totals summary={allTime.data} />
      </Section>
    </Card>
  );
}
