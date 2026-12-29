import { useMutation } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import type { SystemSettings } from "@/bindings/SystemSettings";
import { Choices } from "@/components/choice";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { SwitchRow } from "@/components/form-parts";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { serverAddress } from "./ai-state";
import type { SaveSettings } from "./use-settings";

/** `AI_PERIOD_WEEKS` in Rust. */
const PERIOD_WEEKS = [2, 4, 8, 12];

const FIELD = "h-11 rounded-[13px] bg-card px-3.5 text-[15px] md:text-[15px]";

/** What came of asking the server for its models. */
function Loaded({ models }: { models: string[] }) {
  return models.length > 0 ? (
    <p className="text-[13px] font-medium text-success">
      {t("Connected, {{count}} models found", { count: models.length })}
    </p>
  ) : (
    <p className="text-[13px] text-muted-foreground">
      {t("No models installed. Install one with “ollama pull qwen2.5:7b”.")}
    </p>
  );
}

/** Summaries of activities and explanations of the training from an Ollama server. */
export function AiDialog({
  settings,
  onSave,
  onClose,
}: {
  settings: SystemSettings;
  onSave: SaveSettings;
  onClose: () => void;
}) {
  const [url, setUrl] = useState(settings.ai_url);
  const models = useMutation({
    mutationFn: api.aiModels,
    onError: (error) =>
      toast.error(t("Could not reach Ollama: {{error}}", { error: String(error) })),
  });
  const saveUrl = () => {
    const address = serverAddress(url);
    setUrl(address);
    if (address !== settings.ai_url) onSave({ ai_url: address });
  };
  // Escape closes without leaving the field first.
  const close = () => {
    saveUrl();
    onClose();
  };
  // The chosen model stays selectable even before the list was loaded.
  const choices = [...new Set([...(models.data ?? []), settings.ai_model].filter(Boolean))];

  return (
    <DialogFrame
      open
      onClose={close}
      title={t("Summaries (AI)")}
      onSubmit={close}
      actions={
        <Button type="submit" className={`${DIALOG_BUTTON} ml-auto`}>
          {t("Done")}
        </Button>
      }
    >
      <div className="grid gap-4">
        <Card className="rounded-[18px] px-4 py-1">
          <SwitchRow
            label={t("Write summaries")}
            detail={t(
              "A model compares each new activity with your earlier ones. Also applies to the explanations in the training.",
            )}
            isOn={settings.ai_enabled}
            onChange={(ai_enabled) => onSave({ ai_enabled })}
          />
        </Card>
        <Card className="gap-4 rounded-[18px] px-4 py-4">
          <div className="grid gap-2">
            <Label htmlFor="ai-url">{t("Ollama server")}</Label>
            <div className="flex gap-2.5">
              <Input
                id="ai-url"
                className={FIELD}
                value={url}
                onChange={(event) => {
                  setUrl(event.target.value);
                  // They were those of another server.
                  models.reset();
                }}
                onBlur={saveUrl}
              />
              <Button
                type="button"
                variant="outline"
                className={DIALOG_BUTTON}
                disabled={models.isPending}
                onClick={() => models.mutate(serverAddress(url))}
              >
                {models.isPending ? t("Loading…") : t("Load models")}
              </Button>
            </div>
            <div aria-live="polite">{models.data && <Loaded models={models.data} />}</div>
          </div>
          <div className="grid gap-2">
            <Label id="ai-model">{t("Model")}</Label>
            <Select
              value={settings.ai_model}
              onValueChange={(ai_model) => onSave({ ai_model })}
              disabled={choices.length === 0}
            >
              <SelectTrigger
                aria-labelledby="ai-model"
                className={`${FIELD} w-full data-[size=default]:h-11`}
              >
                <SelectValue placeholder={t("Load the models first")} />
              </SelectTrigger>
              <SelectContent>
                {choices.map((name) => (
                  <SelectItem key={name} value={name}>
                    {name}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
            <p className="text-[13px] text-muted-foreground">
              {t("Models with 7 to 14 billion parameters (e.g. qwen2.5:14b) work well.")}
            </p>
          </div>
          <div className="grid gap-2">
            <Label>{t("Compare with the last")}</Label>
            <Choices
              label={t("Compare with the last")}
              options={PERIOD_WEEKS.map((value) => ({
                value,
                label: t("{{count}} week", { count: value }),
              }))}
              value={settings.ai_period_weeks}
              onChange={(ai_period_weeks) => onSave({ ai_period_weeks })}
            />
          </div>
        </Card>
        <p className="text-[13px] leading-[19px] text-muted-foreground">
          {t(
            "The data only goes to the server you enter here. Daily values aren't given to it. AI can be wrong.",
          )}
        </p>
      </div>
    </DialogFrame>
  );
}
