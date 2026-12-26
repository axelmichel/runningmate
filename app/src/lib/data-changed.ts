import type { Query, QueryClient } from "@tanstack/react-query";
import { listen } from "@tauri-apps/api/event";

/** Sent by the backend after activities, goals, gear or the user's details changed. */
const DATA_CHANGED_EVENT = "data://changed";

/**
 * Queries a data change leaves alone: the sources of the fix editors, which would drop unsaved
 * edits when loaded again, and what is slow or goes online without depending on the change.
 * Tracks are parsed from the archive once per session (see `useSeries`).
 */
const KEPT = new Set<unknown>([
  "fixSource",
  "pendingFixSource",
  "routeAlongPaths",
  "libraryThumbnail",
  "photosToShrink",
  "series",
]);

/**
 * Loads the open views again whenever the backend reports changed data, whether it arrived in
 * the background or through an action in the app. They keep showing what they have meanwhile,
 * so dialogs stay open and nothing scrolls back to the start.
 */
export function reloadOnDataChanges(queryClient: QueryClient) {
  const reloads = (query: Query) => !KEPT.has(query.queryKey[0]);
  void listen(DATA_CHANGED_EVENT, () => {
    // Running loads are left to finish: starting them over would drop a further page of the
    // feed. They would count as fresh once done, although they may have read the data before the
    // change, so they are loaded once more then.
    const once = { cancelRefetch: false };
    const running = queryClient
      .getQueryCache()
      .findAll({ predicate: reloads })
      .map(({ queryKey, promise }) => ({ queryKey, promise }));
    void queryClient.invalidateQueries({ predicate: reloads }, once);
    for (const { queryKey, promise } of running) {
      void promise?.then(
        () => queryClient.invalidateQueries({ queryKey, exact: true }, once),
        // Cancelled, or failed: nothing that could pass for current.
        () => {},
      );
    }
  });
}
