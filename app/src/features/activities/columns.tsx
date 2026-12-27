import type { ReactNode } from "react";

import type { ActivityRow } from "@/bindings/ActivityRow";
import type { SortField } from "@/bindings/SortField";
import type { ViewMode } from "@/bindings/ViewMode";
import { ActivitySessionMark } from "@/features/calendar/session-mark";
import { clock, dayTitle, timeOfDay } from "@/features/calendar/period-texts";
import { localDay } from "@/features/dashboard/dashboard";
import { GoalStar } from "@/features/goals/goal-star";
import { TrophyBadge } from "@/features/segments/trophy";
import { t, tk } from "@/i18n";
import { formatMinSec, formatNumber } from "@/lib/format";

import { SportTile } from "./sport-tile";

export type Column = {
  /** Translation key. */
  header: string;
  sortField: SortField;
  align?: "right";
  /** Fixed width in px; required for columns that can be pinned (the first two of a view). */
  width?: number;
  /** `today` is the local day; `onOpen` opens the activity. */
  render: (row: ActivityRow, today: string, onOpen: () => void) => ReactNode;
};

type ColumnKey =
  | "type"
  | "date"
  | "title"
  | "location"
  | "duration"
  | "distance"
  | "elevationGain"
  | "avgSpeed"
  | "avgPace"
  | "avgHeartRate"
  | "totalSteps"
  | "avgPower"
  | "pause";

const COLUMNS: Record<ColumnKey, Column> = {
  type: {
    header: tk("Type"),
    sortField: "type",
    width: 62,
    render: (row) => (
      <span
        role="img"
        aria-label={t(row.displayType ?? "")}
        title={t(row.displayType ?? "")}
        className="flex"
      >
        <SportTile view={row.viewMode} size={32} />
      </span>
    ),
  },
  date: {
    header: tk("Date"),
    sortField: "date",
    width: 170,
    render: (row, today) =>
      row.date !== null &&
      `${dayTitle(localDay(new Date(row.date * 1000)), today)} · ${timeOfDay(row.date)}`,
  },
  title: {
    header: tk("Title"),
    sortField: "title",
    width: 240,
    render: (row, _, onOpen) => (
      <div className="flex items-center gap-1.5">
        <button
          type="button"
          data-private
          className="min-w-0 flex-1 truncate rounded text-left text-[15px] font-semibold outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/50"
          title={row.title ?? undefined}
          onClick={(event) => {
            // The row would only select it.
            event.stopPropagation();
            onOpen();
          }}
          // Counted by the clicks, and the row would open it once more.
          onDoubleClick={(event) => event.stopPropagation()}
        >
          {row.title || t("Activity")}
        </button>
        <GoalStar activityId={row.id} className="bg-transparent p-0 [&_svg]:size-4" />
        <ActivitySessionMark activityId={row.id} enabled />
        <TrophyBadge activityId={row.id} className="bg-transparent p-0 [&_svg]:size-4" />
      </div>
    ),
  },
  location: {
    header: tk("Location"),
    sortField: "location",
    width: 200,
    render: (row) => (
      <span data-private className="block truncate" title={row.location ?? undefined}>
        {row.location}
      </span>
    ),
  },
  duration: {
    header: tk("Duration"),
    sortField: "duration",
    align: "right",
    render: (row) => (row.duration === null ? "–" : clock(row.duration)),
  },
  distance: {
    header: tk("Distance"),
    sortField: "distance",
    align: "right",
    render: (row) => (
      <span className="font-semibold">
        {row.distance == null ? "–" : `${formatNumber(row.distance, 2)} km`}
      </span>
    ),
  },
  elevationGain: {
    header: tk("Elevation (m)"),
    sortField: "elevationGain",
    align: "right",
    render: (row) => formatNumber(row.elevationGain),
  },
  avgSpeed: {
    header: tk("Speed (km/h)"),
    sortField: "avgSpeed",
    align: "right",
    render: (row) => formatNumber(row.avgSpeed, 1),
  },
  avgPace: {
    header: tk("Pace (/km)"),
    sortField: "avgPace",
    align: "right",
    render: (row) => formatMinSec(row.avgPace),
  },
  avgHeartRate: {
    header: tk("HR (bpm)"),
    sortField: "avgHeartRate",
    align: "right",
    render: (row) => formatNumber(row.avgHeartRate),
  },
  totalSteps: {
    header: tk("Steps"),
    sortField: "totalSteps",
    align: "right",
    render: (row) => formatNumber(row.totalSteps),
  },
  avgPower: {
    header: tk("Power (W)"),
    sortField: "avgPower",
    align: "right",
    render: (row) => formatNumber(row.avgPower),
  },
  pause: {
    header: tk("Pause"),
    sortField: "pause",
    align: "right",
    render: (row) => formatMinSec(row.pause),
  },
};

const BASE: ColumnKey[] = ["date", "title", "duration", "distance", "elevationGain", "avgSpeed"];

/** Column sets per view, from `ui/table_builder.py`. */
const VIEW_COLUMNS: Record<ViewMode, ColumnKey[]> = {
  All: ["type", "date", "title", "duration", "distance"],
  Running: [...BASE, "avgPace", "avgHeartRate", "totalSteps", "pause"],
  Walking: [...BASE, "avgPace", "avgHeartRate", "totalSteps"],
  Cycling: [...BASE, "avgPace", "avgHeartRate", "avgPower", "pause"],
};

/** Columns that can be switched on in the table header, shown after the title. */
export type OptionalColumn = "location";

export const OPTIONAL_COLUMNS: { key: OptionalColumn; label: string }[] = [
  { key: "location", label: tk("Location") },
];

export function columnsFor(view: ViewMode, optional: OptionalColumn[] = []): Column[] {
  const keys = VIEW_COLUMNS[view].flatMap((key): ColumnKey[] =>
    key === "title"
      ? ["title", ...OPTIONAL_COLUMNS.map((c) => c.key).filter((k) => optional.includes(k))]
      : [key],
  );
  return keys.map((key) => COLUMNS[key]);
}
