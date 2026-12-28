import { Info, Link2, Smartphone } from "lucide-react";
import { useState } from "react";

import type { DailyKind } from "@/bindings/DailyKind";
import type { TrendSpan } from "@/bindings/TrendSpan";
import { BackToCurrent } from "@/components/back-to-current";
import { Choices, Switch } from "@/components/choice";
import { PageBody, PageColumns } from "@/components/page";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { DayBand } from "@/features/calendar/day-band";
import {
  dayOfBand,
  goneTo,
  hasLater,
  periodOf,
  turned,
  viewedAs,
  type PeriodKind,
  type Shown,
} from "@/features/calendar/period";
import { PeriodHead } from "@/features/calendar/period-head";
import { backLabel, periodTitle } from "@/features/calendar/period-texts";
import { localDay } from "@/features/dashboard/dashboard";
import { useToday } from "@/features/dashboard/use-today";
import { t } from "@/i18n";

import { DayCourse } from "./day-course";
import { DayMeasures } from "./day-measures";
import { Explanation, ExplanationBar } from "./explanation";
import { LoadError } from "./parts";
import { MonthDays, MonthTiles } from "./month-values";
import { PeriodGoals } from "./period-goals";
import { Trend } from "./trend";
import { useDailyValuesInfo, useDay, useMonth, useWeek } from "./use-daily-values";
import { MONTH_KINDS, TREND_KINDS, emptyText, kindOptions } from "./value-texts";
import { WeekMeasures, WeekSteps } from "./week-values";

/** Where the month has its explanation. */
const EXPLANATION = "value-explanation";
const NOTHING = { rows: new Map(), sessions: new Map(), newIds: new Set<number>() };

type Props = {
  shown: Shown;
  onShown: (shown: Shown) => void;
  /** The last day the iPhone sent. Nothing is known of later ones, so there is no way to them. */
  last: string;
  today: string;
  /** Unix timestamp. */
  now: number;
  onGoals: () => void;
};
type TrendProps = {
  kind: DailyKind;
  onKind: (kind: DailyKind) => void;
  span: TrendSpan;
  onSpan: (span: TrendSpan) => void;
};

/** The days of the period shown and the ways to others, for its head. */
function headOf({ shown, onShown, last, today }: Props) {
  const day = shown.day ?? last;
  const period = periodOf(shown.kind, day);
  return {
    period,
    day,
    turning: {
      hasNext: hasLater(period, last),
      onTurn: (direction: -1 | 1) => onShown(turned(shown, direction, last)),
    },
    choice: {
      title: periodTitle(period, today),
      day,
      today: last,
      todayLabel: last === today ? undefined : t("Last synced day"),
      onDay: (next: string) => onShown(goneTo(shown, next, last)),
      onToday: () => onShown(goneTo(shown, last, last)),
    },
  };
}

function KindTrend({ kind, onKind, today, ...span }: TrendProps & { today: string }) {
  return (
    <>
      <Choices
        label={t("Value")}
        options={kindOptions(TREND_KINDS)}
        value={kind}
        onChange={onKind}
      />
      <Trend kind={kind} today={today} {...span} />
    </>
  );
}

function DayPage({ trend, ...props }: Props & { trend: TrendProps }) {
  const { shown, onShown, last, today, now, onGoals } = props;
  const { day, period, turning } = headOf(props);
  const { data: view, error } = useDay(day);
  return (
    <>
      <DayBand
        {...NOTHING}
        {...turning}
        day={day}
        today={today}
        last={last}
        onDay={(next) => onShown(dayOfBand(shown, next, last))}
      />
      <PageColumns
        first={
          <>
            <LoadError error={error} />
            {view && <DayCourse view={view} today={today} />}
            <PeriodGoals period={period} today={today} now={now} onGoals={onGoals} />
          </>
        }
        second={
          view && (
            <DayMeasures view={view} today={today} picked={trend.kind} onPick={trend.onKind} />
          )
        }
        third={<KindTrend {...trend} today={today} />}
      />
    </>
  );
}

function WeekPage({ trend, ...props }: Props & { trend: TrendProps }) {
  const { today, now, onGoals } = props;
  const { period, turning, choice } = headOf(props);
  const { data: view, error } = useWeek(period.first);
  return (
    <PageColumns
      first={
        <>
          <Card className="gap-2 rounded-[18px] px-2.5 pt-1.5 pb-3.5">
            <PeriodHead kind="week" {...turning} {...choice} />
            <div className="px-1.5">
              <LoadError error={error} />
              {view && <WeekSteps view={view} today={today} />}
            </div>
          </Card>
          <PeriodGoals period={period} today={today} now={now} onGoals={onGoals} />
        </>
      }
      second={
        view && <WeekMeasures measures={view.measures} picked={trend.kind} onPick={trend.onKind} />
      }
      third={<KindTrend {...trend} today={today} />}
    />
  );
}

function MonthPage({ trend, ...props }: Props & { trend: TrendProps }) {
  const { last, today, now, onGoals } = props;
  const { kind, onKind, ...span } = trend;
  const { period, turning, choice } = headOf(props);
  const { data: view, error } = useMonth(kind, period.first);
  return (
    <>
      <Choices
        label={t("Value")}
        options={kindOptions(MONTH_KINDS)}
        value={kind}
        onChange={onKind}
      />
      <PageColumns
        thirdUnder="second"
        first={
          <>
            <Card className="gap-1 rounded-[18px] px-2.5 pt-1.5 pb-3.5">
              <PeriodHead kind="month" {...turning} {...choice} />
              <div className="px-1.5">
                <LoadError error={error} />
                <MonthDays
                  // Another month or value begins without a picked day.
                  key={`${kind} ${period.first}`}
                  month={period}
                  kind={kind}
                  view={view}
                  last={last}
                  today={today}
                />
              </div>
            </Card>
            {view && <MonthTiles kind={kind} view={view} today={today} />}
            <PeriodGoals period={period} today={today} now={now} onGoals={onGoals} />
          </>
        }
        second={<Trend kind={kind} today={today} {...span} />}
        third={
          <div id={EXPLANATION}>
            <Explanation kind={kind} />
          </div>
        }
      />
    </>
  );
}

/** Without any value: how to get some. */
function NoValues({ text, onConnect }: { text: string; onConnect?: () => void }) {
  return (
    <Card className="mx-auto mt-[70px] w-[520px] max-w-full items-center gap-3 px-6 py-10 text-center">
      <span className="flex size-16 items-center justify-center rounded-[20px] bg-muted text-primary">
        <Smartphone className="size-7" />
      </span>
      <h2 className="mt-1.5 text-[22px] leading-7 font-semibold">{t("No daily values yet")}</h2>
      <p className="text-[15px] leading-[22px] text-muted-foreground">{text}</p>
      {onConnect && (
        <Button
          className="h-11 gap-2 rounded-xl px-4 text-[15px] font-semibold"
          onClick={onConnect}
        >
          <Link2 className="size-[18px]" />
          {t("Pair iPhone")}
        </Button>
      )}
    </Card>
  );
}

/** The daily values the iPhone sent, by day, week or month. They can only be looked at. */
export function DailyValuesPage({
  isPaired,
  onConnect,
  onGoals,
}: {
  /** Whether an iPhone is paired, `undefined` until that is known. */
  isPaired: boolean | undefined;
  onConnect: () => void;
  onGoals: () => void;
}) {
  const [shown, setShown] = useState<Shown>({ kind: "day", day: null, picked: null });
  const [trendKind, setTrendKind] = useState<DailyKind>("restingHeartRate");
  const [monthKind, setMonthKind] = useState<DailyKind>("steps");
  const [span, setSpan] = useState<TrendSpan>("quarter");
  const [explained, setExplained] = useState<DailyKind | null>(null);
  const { data: info, error } = useDailyValuesInfo();
  const now = useToday();
  const last = info?.hasValues ? info.last : null;
  const isMonth = shown.kind === "month";

  const page = last !== null && {
    shown,
    onShown: setShown,
    last,
    today: localDay(now),
    now: Math.floor(now.getTime() / 1000),
    onGoals,
    trend: {
      kind: isMonth ? monthKind : trendKind,
      onKind: isMonth ? setMonthKind : setTrendKind,
      span,
      onSpan: setSpan,
    },
  };

  const head = page && headOf(page);

  return (
    <PageBody>
      {head && (
        <BackToCurrent
          label={backLabel(head.period, page.last, page.today)}
          onBack={head.choice.onToday}
        />
      )}
      <div className="flex items-center justify-between gap-4">
        <Switch<PeriodKind>
          label={t("View")}
          options={[
            { value: "day", label: t("Day") },
            { value: "week", label: t("Week") },
            { value: "month", label: t("Month") },
          ]}
          value={shown.kind}
          onChange={(kind) => setShown(viewedAs(shown, kind))}
        />
        {page && (
          <Button
            variant="outline"
            title={t("What the value means")}
            className="h-10 gap-2 rounded-[13px] bg-card px-3.5"
            onClick={() =>
              // The month has it on the page, though maybe further down.
              isMonth
                ? document
                    .getElementById(EXPLANATION)
                    ?.scrollIntoView({ behavior: "smooth", block: "nearest" })
                : setExplained(trendKind)
            }
          >
            <Info className="size-[17px]" />
            {t("Values explained")}
          </Button>
        )}
      </div>
      <LoadError error={error} />
      {page ? (
        <>
          {shown.kind === "day" ? (
            <DayPage {...page} />
          ) : shown.kind === "week" ? (
            <WeekPage {...page} />
          ) : (
            <MonthPage {...page} />
          )}
          <ExplanationBar
            kind={explained}
            onKind={setExplained}
            onClose={() => setExplained(null)}
          />
        </>
      ) : (
        info &&
        isPaired !== undefined && (
          <NoValues
            text={emptyText(info, isPaired)}
            onConnect={info.days === 0 && !isPaired ? onConnect : undefined}
          />
        )
      )}
    </PageBody>
  );
}
