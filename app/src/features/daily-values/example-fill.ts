import type { DailyKind } from "@/bindings/DailyKind";

/** Nobody's values: only where they lie between nothing and the highest of the month. */
export const LOWEST_EXAMPLE = 0.2;

/** How far the example with `value` is filled, by the rule for the days of the month. */
export function exampleFill(kind: DailyKind, value: number): number {
  const zero = kind === "steps" ? 0 : LOWEST_EXAMPLE - (1 - LOWEST_EXAMPLE) * 0.35;
  return (value - zero) / (1 - zero);
}
