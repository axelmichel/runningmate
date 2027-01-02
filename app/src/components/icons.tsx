import { createLucideIcon } from "lucide-react";

/**
 * Activity figures in lucide's style (24 px grid, 2 px round strokes, a dot for the head).
 * Lucide itself only has a standing figure (`PersonStanding`).
 */
export const PersonWalking = createLucideIcon("person-walking", [
  ["circle", { cx: "13", cy: "4", r: "1", key: "head" }],
  ["path", { d: "M12.5 7.5 10.5 13.5", key: "torso" }],
  ["path", { d: "m8 11 4.5-3.5 2.5 3.5", key: "arms" }],
  ["path", { d: "m6.5 21 2-3.5 2-4", key: "back-leg" }],
  ["path", { d: "m10.5 13.5 2.5 3.5 1 4", key: "front-leg" }],
]);

/** A running figure matching `PersonWalking` (lucide has no runner either). */
export const PersonRunning = createLucideIcon("person-running", [
  ["circle", { cx: "15", cy: "4", r: "1", key: "head" }],
  ["path", { d: "M14 7.5 11 13", key: "torso" }],
  ["path", { d: "m8.5 10.5 2-3H14l2.5 3H19", key: "arms" }],
  ["path", { d: "M11 13l3.5 2.5-.5 5", key: "front-leg" }],
  ["path", { d: "m11 13-2.5 4H4.5", key: "back-leg" }],
]);

/** A gauge standing on a line, for the fitness page. */
export const GaugeOnLine = createLucideIcon("gauge-on-line", [
  ["path", { d: "M22 12h-2M4 12H2M12 2v2M19 5l-1.5 1.5M5 5l1.5 1.5", key: "marks" }],
  ["path", { d: "m12 14 4-4", key: "needle" }],
  ["path", { d: "M4 16a8.5 8.5 0 1 1 16 0Z", key: "dial" }],
  ["path", { d: "M4 20h16", key: "line" }],
]);

/** A line over bars, for comparing activities. */
export const ChartLines = createLucideIcon("chart-lines", [
  ["path", { d: "M3 3v18h18", key: "axes" }],
  ["path", { d: "m7 16 4-6 4 3 5-8", key: "line" }],
  ["path", { d: "M7 20v-2M12 20v-4M17 20v-3", key: "bars" }],
]);
