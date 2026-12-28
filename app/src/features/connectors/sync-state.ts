import { useQuery } from "@tanstack/react-query";

import type { IphoneError } from "@/bindings/IphoneError";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
import type { IphoneSyncStep } from "@/bindings/IphoneSyncStep";
import { useNow } from "@/hooks/use-now";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate } from "@/lib/format";

const MINUTE = 60;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
/** The iPhone starts every sync, so the state is asked for this often (ms). */
const POLL = 30_000;

/** "4 min ago", and after a day "on Dec 24, 2026". Unix seconds. */
export function ago(time: number, now: number): string {
  const seconds = now - time;
  if (seconds < MINUTE) return t("just now");
  if (seconds < HOUR) return t("{{minutes}} min ago", { minutes: Math.floor(seconds / MINUTE) });
  if (seconds < DAY) return t("{{hours}} h ago", { hours: Math.floor(seconds / HOUR) });
  return t("on {{date}}", { date: formatDate(time) });
}

const STEPS: Record<IphoneSyncStep, () => string> = {
  details: () => t("your details"),
  activities: () => t("activities"),
  gear: () => t("shoes and bikes"),
  goals: () => t("goals"),
  training: () => t("training plans"),
  segments: () => t("segments"),
  dailyValues: () => t("daily values"),
};

/** "Sync failed at goals: …" */
export function failureText({ step, message }: IphoneError): string {
  return step
    ? t("Sync failed at {{step}}: {{message}}", { step: STEPS[step](), message })
    : t("Sync failed: {{message}}", { message });
}

export type SyncState = {
  text: string;
  /** Something failed in the last sync; the text says what. */
  hasFailed: boolean;
  /** Synced within a day, and the iPhone can sync again. */
  isCurrent: boolean;
  isPaired: boolean;
  hasSynced: boolean;
};

/** How far the exchange with the iPhone has come. */
export function syncState({ on, paired, lastError }: IphoneStatus, now: number): SyncState {
  if (!paired) {
    return {
      text: t("No iPhone paired"),
      hasFailed: false,
      isCurrent: false,
      isPaired: false,
      hasSynced: false,
    };
  }
  const { lastSync } = paired;
  const synced = lastError
    ? `${failureText(lastError)} · ${ago(lastError.time, now)}`
    : lastSync === null
      ? t("iPhone paired, not synced yet")
      : t("iPhone synced {{ago}}", { ago: ago(lastSync, now) });
  return {
    text: on ? synced : `${synced} · ${t("not reachable while switched off")}`,
    hasFailed: lastError !== null,
    isCurrent: on && !lastError && lastSync !== null && now - lastSync < DAY,
    isPaired: true,
    hasSynced: lastSync !== null,
  };
}

/** Nothing until it is known. */
export function useSyncState(): SyncState | null {
  const { data } = useQuery({
    queryKey: ["iphone"],
    queryFn: api.iphoneStatus,
    // After an error, such as a locked keychain, it isn't asked for again and again.
    refetchInterval: ({ state }) => (state.status === "error" ? false : POLL),
  });
  const now = useNow(POLL);
  return data ? syncState(data, now) : null;
}
