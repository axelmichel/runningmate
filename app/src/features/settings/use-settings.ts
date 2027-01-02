import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";

import type { SystemSettings } from "@/bindings/SystemSettings";
import { useTheme, type Theme } from "@/hooks/use-theme";
import { setLanguage, t } from "@/i18n";
import { api } from "@/lib/api";

/** What a setting becomes, also from what is saved when its turn comes. */
type Change = Partial<SystemSettings> | ((current: SystemSettings) => Partial<SystemSettings>);

export type SaveSettings = (change: Change) => void;

/**
 * The settings plus a mutation that saves them; changes save immediately. Each change is applied
 * to the latest saved settings and saves run one after another, so two quick changes (ticking a
 * box, then picking a model) can't overwrite each other with an outdated copy.
 */
export function useSettings() {
  const queryClient = useQueryClient();
  const { setTheme } = useTheme();
  const { data: settings, error } = useQuery({ queryKey: ["settings"], queryFn: api.getSettings });
  const save = useMutation({
    scope: { id: "settings" },
    mutationFn: (change: Change) => {
      const current = queryClient.getQueryData<SystemSettings>(["settings"]);
      if (!current) throw new Error("settings not loaded");
      return api.saveSettings({
        ...current,
        ...(typeof change === "function" ? change(current) : change),
      });
    },
    onSuccess: (saved) => {
      queryClient.setQueryData(["settings"], saved);
      setTheme(saved.layout as Theme);
      setLanguage(saved.language);
    },
    onError: (e) => toast.error(t("Could not save settings: {{error}}", { error: String(e) })),
  });
  return { settings, error, save };
}
