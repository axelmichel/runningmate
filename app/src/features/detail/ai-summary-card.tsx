import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Loader2 } from "lucide-react";
import { toast } from "sonner";

import { MoreLink } from "@/features/calendar/section";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { SectionCard } from "./section-card";

/**
 * Summary of the activity against similar and recent ones, written by a local Ollama model.
 * Only shown when AI summaries are turned on in the settings.
 */
export function AiSummaryCard({ activityId }: { activityId: number }) {
  const queryClient = useQueryClient();
  const { data: settings } = useQuery({ queryKey: ["settings"], queryFn: api.getSettings });
  const enabled = !!settings?.ai_enabled && !!settings.ai_model;
  const { data: summary, isPending } = useQuery({
    queryKey: ["aiSummary", activityId],
    queryFn: () => api.getAiSummary(activityId),
    enabled,
  });
  const generate = useMutation({
    mutationFn: () => api.generateAiSummary(activityId),
    onSuccess: (saved) => queryClient.setQueryData(["aiSummary", activityId], saved),
    onError: (error) =>
      toast.error(t("Could not write the summary: {{error}}", { error: String(error) })),
  });
  if (!enabled || isPending) return null;

  return (
    <SectionCard
      title={t("Summary")}
      aside={
        generate.isPending ? (
          <Loader2 className="size-4 animate-spin text-primary" />
        ) : (
          <MoreLink
            label={summary ? t("Rewrite") : t("Write summary")}
            onClick={() => generate.mutate()}
          />
        )
      }
    >
      {summary ? (
        <>
          <p data-private className="text-[15px] leading-[22px] whitespace-pre-wrap">
            {summary.text}
          </p>
          <p className="text-[13px] text-muted-foreground">
            {t("Written by {{model}} on this computer. AI can be wrong.", { model: summary.model })}
          </p>
        </>
      ) : (
        <p className="text-sm text-muted-foreground">
          {generate.isPending ? t("Comparing with your earlier activities…") : t("No summary yet.")}
        </p>
      )}
    </SectionCard>
  );
}
