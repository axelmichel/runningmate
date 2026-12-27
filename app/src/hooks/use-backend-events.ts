import { useQueryClient } from "@tanstack/react-query";
import { listen } from "@tauri-apps/api/event";
import { useEffect } from "react";

import { invalidateSegments } from "@/features/segments/segment-math";
import { useTheme, type Theme } from "@/hooks/use-theme";
import { setLanguage } from "@/i18n";
import { api } from "@/lib/api";

/** What the backend tells every window, beside the changed data (see `reloadOnDataChanges`). */
export function useBackendEvents() {
  const queryClient = useQueryClient();
  const { setTheme } = useTheme();

  // settings.json is the source of truth for the theme (shared with the Python app).
  useEffect(() => {
    const apply = () => {
      api
        .getSettings()
        .then((settings) => {
          setTheme(settings.layout as Theme);
          setLanguage(settings.language);
        })
        .catch(() => {});
    };
    apply();
    const unlisten = listen("settings://changed", () => {
      apply();
      void queryClient.invalidateQueries({ queryKey: ["settings"] });
    });
    return () => {
      void unlisten.then((stop) => stop());
    };
  }, [queryClient, setTheme]);

  useEffect(() => {
    const unlisten = [
      // Weather and the AI summary are fetched in the background after an import.
      listen<number>("activity://updated", ({ payload }) => {
        void queryClient.invalidateQueries({ queryKey: ["weather", payload] });
        void queryClient.invalidateQueries({ queryKey: ["aiSummary", payload] });
      }),
      // Fixed in one window, and shown in another.
      listen<number>("track://changed", ({ payload }) => {
        void queryClient.invalidateQueries({ queryKey: ["series", payload] });
      }),
      // Passes over a new segment are found in the background.
      listen<number>("segments://updated", () => invalidateSegments(queryClient)),
    ];
    return () => unlisten.forEach((listening) => void listening.then((stop) => stop()));
  }, [queryClient]);
}
