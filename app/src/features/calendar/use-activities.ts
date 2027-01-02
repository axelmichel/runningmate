import { useQuery } from "@tanstack/react-query";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { during } from "@/features/activities/search-query";
import { api } from "@/lib/api";

import { secondsOf, type Days } from "./period";

/** More than anyone does in two years. */
const ALL = 10_000;

/** The activities of these days that match the filter, newest first; `undefined` until known. */
export function useActivitiesOf(days: Days, view: ViewMode, filter: ActivityFilter) {
  const query = during(filter, secondsOf(days));
  return useQuery({
    queryKey: ["activities", "period", view, query],
    queryFn: () =>
      api.listActivities({
        viewMode: view,
        offset: 0,
        limit: ALL,
        sortField: "date",
        sortDirection: "desc",
        filter: query,
      }),
  }).data?.rows;
}
