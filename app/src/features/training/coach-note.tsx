import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Loader2 } from "lucide-react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { t } from "@/i18n";
import { api } from "@/lib/api";

/**
 * A coach's note on a plan week or, with `sessionId`, on a session and its run, written by the
 * local Ollama model. Only shown when AI is turned on in the settings; the plan never needs it.
 */
export function CoachNote({
  planId,
  week = null,
  isNow = true,
  sessionId = null,
}: {
  planId: number;
  week?: number | null;
  /** Whether `week` is the current one, rather than of a plan before its start or after its end. */
  isNow?: boolean;
  sessionId?: number | null;
}) {
  const queryClient = useQueryClient();
  const { data: settings } = useQuery({ queryKey: ["settings"], queryFn: api.getSettings });
  const enabled = !!settings?.ai_enabled && !!settings.ai_model;
  const key = ["training", "note", planId, week, sessionId];
  const { data: note, isPending } = useQuery({
    queryKey: key,
    queryFn: () => api.getTrainingNote(planId, week, sessionId),
    enabled,
  });
  const generate = useMutation({
    mutationFn: () => api.generateTrainingNote(planId, week, sessionId),
    onSuccess: (saved) => queryClient.setQueryData(key, saved),
    onError: (error) =>
      toast.error(t("Could not write the note: {{error}}", { error: String(error) })),
  });
  if (!enabled || isPending) return null;

  return (
    <Card className="gap-3 rounded-[18px] px-4 py-3.5">
      <div className="flex items-center gap-3">
        <div className="min-w-0 flex-1">
          <h2 className="text-[17px] leading-6 font-semibold">
            {week === null
              ? t("Coach comment")
              : isNow
                ? t("This week explained")
                : t("Week {{week}} explained", { week: week + 1 })}
          </h2>
          {week !== null && (
            <p className="text-[13px] leading-[19px] text-muted-foreground">
              {t("A model on your Mac explains what week {{week}} is about.", { week: week + 1 })}
            </p>
          )}
        </div>
        <Button
          type="button"
          size="xl"
          variant="outline"
          className="text-sm text-primary"
          disabled={generate.isPending}
          onClick={() => generate.mutate()}
        >
          {generate.isPending && <Loader2 className="animate-spin" />}
          {note ? t("Rewrite") : week === null ? t("Comment") : t("Explain")}
        </Button>
      </div>
      {note ? (
        <>
          <p className="text-sm whitespace-pre-wrap">{note.text}</p>
          <p className="text-xs text-muted-foreground">
            {t("Written by {{model}} on this computer. AI can be wrong.", { model: note.model })}
          </p>
        </>
      ) : (
        generate.isPending && <p className="text-sm text-muted-foreground">{t("Writing…")}</p>
      )}
    </Card>
  );
}
