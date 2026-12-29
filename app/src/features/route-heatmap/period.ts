import { OPEN_RANGE, type RangeInput } from "@/features/connectors/range";

/** What the heat map shows: everything, the running year or days of one's own. */
export type Period = "all" | "year" | "custom";

/** The days of a period; `custom` are those typed in, kept while another period is chosen. */
export function periodRange(period: Period, custom: RangeInput, today: Date): RangeInput {
  if (period === "custom") return custom;
  if (period === "all") return OPEN_RANGE;
  const year = today.getFullYear();
  return { from: `${year}-01-01`, to: `${year}-12-31` };
}
