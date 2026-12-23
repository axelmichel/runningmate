import { useQuery } from "@tanstack/react-query";
import { useMemo } from "react";

import { localDay } from "./dashboard";

/**
 * Now, as of when the current day was first seen. It moves on when the data is loaded again on a
 * later day, so what counts up to or from today reaches what arrives after midnight.
 */
export function useToday(): Date {
  const { data } = useQuery({
    queryKey: ["today"],
    queryFn: () => Date.now(),
    initialData: () => Date.now(),
    // Within a day the first moment stays, so the other queries keep their keys.
    structuralSharing: (before, now) =>
      localDay(new Date(before as number)) === localDay(new Date(now as number)) ? before : now,
  });
  return useMemo(() => new Date(data), [data]);
}
