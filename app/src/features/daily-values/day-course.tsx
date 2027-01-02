import type { DayView } from "@/bindings/DayView";
import { Card } from "@/components/ui/card";
import { SPORT_COLORS, sportName, type ViewMode } from "@/features/activities/view-mode";
import { hourOfDay, timeOfDay } from "@/features/calendar/period-texts";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";

import { Legend } from "./parts";
import {
  kindName,
  measure,
  measureWithUnit,
  rounded,
  stepsSpoken,
  usualStepsLabel,
} from "./value-texts";

/** The least steps in an hour that fill the height, so that few steps look like few. */
const LEAST_TOP = 1000;
/** Of the highest bar, in pixels. */
const HIGHEST = 96;
/** Of an activity, in hours: a short one stays visible. */
const NARROWEST = 0.4;

const sportColor = (view: ViewMode) =>
  view === "All" ? "var(--muted-foreground)" : SPORT_COLORS[view];
const nameOf = (view: ViewMode) => (view === "All" ? t("Other sports") : sportName(view));

const percent = (share: number) => `${share * 100}%`;

/** The steps of a day against what is usual, and when one slept, walked and trained. */
export function DayCourse({ view, today }: { view: DayView; today: string }) {
  const { hours, asleep, activities, sleep, steps, training, until } = view;
  const isToday = view.day === today;
  const place = (time: number) =>
    Math.min(1, Math.max(0, (time - view.start) / (view.end - view.start)));
  const top = Math.max(
    LEAST_TOP,
    ...hours.flatMap((hour) => [hour.usual ?? 0, hour.everyday ?? 0]),
  );
  const longest =
    asleep.length > 0 ? asleep.reduce((a, b) => (b[1] - b[0] > a[1] - a[0] ? b : a)) : null;
  const sports = [...new Set(activities.map((activity) => activity.view))];
  const isSplit = hours.some(({ everyday }) => everyday !== null);
  const hasUsual = view.usualSteps !== null;

  const block = (from: number, to: number, color: string, key: string, least = 0) => {
    const width = Math.max(place(to) - place(from), least);
    return (
      <div
        key={key}
        className="absolute top-1.5 bottom-0"
        style={{
          left: percent(Math.min(place(from), 1 - width)),
          width: percent(width),
          background: color,
        }}
      />
    );
  };
  const bars = (of: "usual" | "everyday", share: number, color: string) =>
    hours.map((hour, i) => (
      <div
        key={`${of} ${i}`}
        className="absolute bottom-0"
        style={{
          left: percent((i + 0.5 - share / 2) / hours.length),
          width: percent(share / hours.length),
          height: ((hour[of] ?? 0) / top) * HIGHEST,
          background: color,
        }}
      />
    ));
  const labels = [0, 6, 12, 18].map((hour) => {
    const time = parseLocalDay(view.day)!;
    time.setHours(hour);
    return { hour, at: place(time.getTime() / 1000) };
  });

  return (
    <Card className="gap-3 rounded-[18px] px-4 pt-3.5 pb-4">
      <div className="flex items-end justify-between gap-2.5">
        <div>
          <h2 className="text-[13px] leading-[18px] font-normal text-muted-foreground">
            {t("Steps")}
          </h2>
          <div className="text-[32px] leading-[38px] font-semibold tracking-[-0.02em] tabular-nums">
            {formatNumber(steps)}
          </div>
        </div>
        {view.usualSteps !== null && (
          <div className="text-right text-[13px] leading-[18px] text-muted-foreground">
            {usualStepsLabel(until, isToday)}
            <div className="text-base leading-[21px] font-semibold text-foreground tabular-nums">
              {rounded(view.usualSteps, 50)}
            </div>
          </div>
        )}
      </div>
      <div className="grid gap-1.5">
        <div
          role="img"
          aria-label={[
            ...(steps === null ? [] : [stepsSpoken(steps, training)]),
            ...(sleep === null ? [] : [`${kindName("sleep")} ${measureWithUnit("sleep", sleep)}`]),
            ...activities.map(
              ({ view: sport, from, to }) =>
                `${nameOf(sport)} ${timeOfDay(from)} – ${timeOfDay(to)}`,
            ),
          ].join(", ")}
          className="relative h-28 overflow-hidden border-b"
        >
          {asleep.map(([from, to]) => block(from, to, "var(--sleep)", `sleep ${from}`))}
          {bars("usual", 0.74, "var(--usual-steps)")}
          {bars("everyday", 0.44, "var(--primary)")}
          {activities.map(({ view: sport, from, to }, i) =>
            block(from, to, sportColor(sport), `activity ${i}`, NARROWEST / hours.length),
          )}
          {/* Only where it fits. */}
          {sleep !== null && longest && place(longest[1]) - place(longest[0]) > 0.18 && (
            <span
              className="absolute top-2 pl-2.5 text-xs font-semibold text-(--on-sleep) tabular-nums"
              style={{ left: percent(place(longest[0])) }}
            >
              {measure("sleep", sleep)}
            </span>
          )}
          {isToday && until !== null && (
            <div
              className="absolute inset-y-0 border-l-[1.5px] border-dashed border-foreground"
              style={{ left: percent(place(until)) }}
            />
          )}
        </div>
        <div aria-hidden className="relative h-4 text-xs text-muted-foreground">
          {labels.map(({ hour, at }) => (
            <span
              key={hour}
              className={hour === 0 ? "absolute" : "absolute -translate-x-1/2"}
              style={{ left: percent(at) }}
            >
              {hourOfDay(hour, hour === 0)}
            </span>
          ))}
          <span className="absolute right-0">{hourOfDay(24, false)}</span>
        </div>
      </div>
      <Legend
        entries={[
          ...(asleep.length > 0 ? [{ label: kindName("sleep"), color: "var(--sleep)" }] : []),
          ...(isSplit ? [{ label: t("Everyday"), color: "var(--primary)" }] : []),
          ...sports.map((sport) => ({ label: nameOf(sport), color: sportColor(sport) })),
          ...(hasUsual ? [{ label: t("usual"), color: "var(--usual-steps)" }] : []),
        ]}
      />
    </Card>
  );
}
