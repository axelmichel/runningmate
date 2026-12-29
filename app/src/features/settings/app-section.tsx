import { useQuery } from "@tanstack/react-query";
import { useState } from "react";

import type { SystemSettings } from "@/bindings/SystemSettings";
import { ActionRow, SelectRow, SwitchRow } from "@/components/form-parts";
import { Card } from "@/components/ui/card";
import { SectionHead } from "@/features/calendar/section";
import { mediaMode, setMediaMode, type MediaMode } from "@/features/detail/media-mode";
import type { Theme } from "@/hooks/use-theme";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";

import { AiDialog } from "./ai-dialog";
import { aiState } from "./ai-state";
import { StorageDialog } from "./storage-dialog";
import type { SaveSettings } from "./use-settings";
import { formatBytes } from "./validation";

const LANGUAGES = [
  { value: "en", label: "English" },
  { value: "de", label: "Deutsch" },
  { value: "fr", label: "Français" },
];

const THEMES: { value: Theme; label: string }[] = [
  { value: "system", label: tk("Follow the system") },
  { value: "light", label: tk("Light") },
  { value: "dark", label: tk("Dark") },
];

const MEDIA_MODES: { value: MediaMode; label: string }[] = [
  { value: "ask", label: tk("Ask each time") },
  { value: "copy", label: tk("Always copy") },
  { value: "link", label: tk("Always link") },
];

const translated = <T extends string>(options: { value: T; label: string }[]) =>
  options.map(({ value, label }) => ({ value, label: t(label) }));

/** How the app itself behaves; AI and storage open dialogs of their own. */
export function AppSection({
  settings,
  onSave,
}: {
  settings: SystemSettings;
  onSave: SaveSettings;
}) {
  const [open, setOpen] = useState<"ai" | "storage" | null>(null);
  // Stored locally, not in settings.json.
  const [media, setMedia] = useState<MediaMode>(mediaMode);
  const { data: storage } = useQuery({ queryKey: ["storage"], queryFn: api.storageInfo });
  const close = () => setOpen(null);

  return (
    <section aria-label={t("App")} className="grid gap-3.5">
      <SectionHead title={t("App")} />
      <Card className="gap-0 divide-y rounded-[18px] py-0 [&>*]:px-4">
        <SelectRow
          label={t("Language")}
          detail={t("Also used for the titles of newly imported activities.")}
          options={LANGUAGES}
          value={settings.language}
          onChange={(language) => onSave({ language })}
        />
        <SelectRow
          label={t("Appearance")}
          options={translated(THEMES)}
          value={settings.layout as Theme}
          onChange={(layout) => onSave({ layout })}
        />
        <SelectRow
          label={t("Photos from files")}
          detail={t("Photos from the Photos library are always copied.")}
          options={translated(MEDIA_MODES)}
          value={media}
          onChange={(mode) => {
            setMediaMode(mode);
            setMedia(mode);
          }}
        />
        <SwitchRow
          label={t("Look up place names")}
          detail={t(
            "Names the town and part of town an activity starts in, for the list and the search. Sends the start's coordinates to nominatim.openstreetmap.org, one activity a second, each only once.",
          )}
          isOn={settings.location_lookup}
          onChange={(location_lookup) => onSave({ location_lookup })}
        />
        <ActionRow
          label={t("Summaries (AI)")}
          value={t(aiState(settings))}
          valueClassName="font-medium text-primary"
          onClick={() => setOpen("ai")}
        />
        <ActionRow
          label={t("Storage and photo size")}
          value={storage && formatBytes(storage.totalSize)}
          valueClassName="font-medium text-primary"
          onClick={() => setOpen("storage")}
        />
      </Card>
      {open === "ai" && <AiDialog settings={settings} onSave={onSave} onClose={close} />}
      {open === "storage" && <StorageDialog settings={settings} onSave={onSave} onClose={close} />}
    </section>
  );
}
