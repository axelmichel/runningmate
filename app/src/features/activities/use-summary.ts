import { useQuery } from "@tanstack/react-query";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { api } from "@/lib/api";

import { withSearch } from "./search-query";

/** What the view's activities that match the filter add up to. */
export function useSummary(view: ViewMode, filter: ActivityFilter) {
  const query = withSearch(filter);
  return useQuery({
    queryKey: ["activities", "summary", view, query],
    queryFn: () => api.activitySummary(view, query),
  }).data;
}
