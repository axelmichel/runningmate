import type { SystemSettings } from "@/bindings/SystemSettings";
import { tk } from "@/i18n";

/** Whether summaries are written and where; a translation key. Without a model none are. */
export function aiState({
  ai_enabled,
  ai_model,
  ai_url,
}: Pick<SystemSettings, "ai_enabled" | "ai_model" | "ai_url">): string {
  if (!ai_enabled) return tk("Off");
  if (!ai_model) return tk("No model chosen");
  return isLocal(ai_url) ? tk("On · local") : tk("On");
}

function isLocal(url: string): boolean {
  try {
    return ["localhost", "127.0.0.1", "[::1]"].includes(new URL(url).hostname);
  } catch {
    return false;
  }
}

/** An address as it is saved, without slashes at its end. */
export const serverAddress = (text: string) => text.trim().replace(/\/+$/, "");
