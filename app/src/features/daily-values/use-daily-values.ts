import { useQuery } from "@tanstack/react-query";

import type { DailyKind } from "@/bindings/DailyKind";
import type { TrendSpan } from "@/bindings/TrendSpan";
import { api } from "@/lib/api";

// All begin with "dailyValues", so they are loaded again together, as after a deletion.

/** How much is stored, as of when and up to which day. */
export const useDailyValuesInfo = () =>
  useQuery({ queryKey: ["dailyValues"], queryFn: api.dailyValuesInfo });

export const useDay = (day: string) =>
  useQuery({ queryKey: ["dailyValues", "day", day], queryFn: () => api.dailyValuesDay(day) });

export const useWeek = (day: string) =>
  useQuery({ queryKey: ["dailyValues", "week", day], queryFn: () => api.dailyValuesWeek(day) });

export const useMonth = (kind: DailyKind, day: string) =>
  useQuery({
    queryKey: ["dailyValues", "month", kind, day],
    queryFn: () => api.dailyValuesMonth(kind, day),
  });

export const useTrend = (kind: DailyKind, span: TrendSpan) =>
  useQuery({
    queryKey: ["dailyValues", "trend", kind, span],
    queryFn: () => api.dailyValuesTrend(kind, span),
  });
