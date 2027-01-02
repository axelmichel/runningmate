import { useId } from "react";

import { cn } from "@/lib/utils";

import { CURVE_WIDTH, curvePath, type Axis, type Range } from "./course-math";
import { ZONE_COLORS, zoneGradient } from "./zone-gradient";

export type Line = {
  values: (number | null)[];
  color: string;
  isFilled?: boolean;
  isDashed?: boolean;
};

/** Curves over the course of an activity, as wide as there is room. */
export function Curve({
  axis,
  lines,
  range,
  height,
  isReversed,
  ticks = [],
  zoneBounds,
}: {
  axis: Axis;
  lines: Line[];
  range: Range;
  height: number;
  /** Low values at the top, such as a fast pace. */
  isReversed?: boolean;
  /** Places 0–1 of the lines across. */
  ticks?: number[];
  /** Upper bounds of the heart-rate zones, whose colours the line then takes. */
  zoneBounds?: number[];
}) {
  const id = useId();
  const bands = zoneBounds ? zoneGradient(range.min, range.max, zoneBounds) : [];
  return (
    <svg
      aria-hidden
      viewBox={`0 0 ${CURVE_WIDTH} ${height}`}
      preserveAspectRatio="none"
      className="block w-full overflow-visible border-b"
      style={{ height }}
    >
      {bands.length > 0 && (
        <linearGradient id={id} gradientUnits="userSpaceOnUse" x1={0} y1={0} x2={0} y2={height}>
          {bands.flatMap(({ zone, from, to }) =>
            [from, to].map((offset) => (
              <stop
                key={`${zone}-${offset}`}
                offset={offset}
                style={{ stopColor: ZONE_COLORS[zone - 1] }}
              />
            )),
          )}
        </linearGradient>
      )}
      {ticks.map((place) => (
        <line
          key={place}
          x1={place * CURVE_WIDTH}
          x2={place * CURVE_WIDTH}
          y1={0}
          y2={height}
          className="stroke-border"
          vectorEffect="non-scaling-stroke"
        />
      ))}
      {lines.map(({ values, color, isFilled, isDashed }, i) => {
        const path = curvePath(axis, values, range, height, isReversed);
        const stroke = bands.length > 0 ? `url(#${id})` : color;
        return (
          <g key={i}>
            {isFilled && (
              <path
                d={`${path}L${CURVE_WIDTH} ${height}L0 ${height}Z`}
                style={{ fill: color }}
                fillOpacity={0.16}
              />
            )}
            <path
              d={path}
              fill="none"
              style={{ stroke }}
              strokeWidth={2}
              strokeLinejoin="round"
              strokeDasharray={isDashed ? "5 4" : undefined}
              vectorEffect="non-scaling-stroke"
            />
          </g>
        );
      })}
    </svg>
  );
}

/** Colour, name and value of a line. */
export function LineLegend({
  color,
  isDashed,
  label,
  className,
  children,
}: {
  color: string;
  isDashed?: boolean;
  label: string;
  className?: string;
  children?: React.ReactNode;
}) {
  return (
    <div className={cn("text-[13px] leading-[18px]", className)}>
      <span className="flex items-center gap-2 text-muted-foreground">
        <span
          aria-hidden
          className="w-4 border-t-[3px]"
          style={{ borderColor: color, borderTopStyle: isDashed ? "dashed" : "solid" }}
        />
        {label}
      </span>
      {children}
    </div>
  );
}
