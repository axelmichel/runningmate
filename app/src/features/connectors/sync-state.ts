import { useQuery, useQueryClient } from "@tanstack/react-query";
import { listen } from "@tauri-apps/api/event";
import { useEffect } from "react";

import type { IphoneDailyValues } from "@/bindings/IphoneDailyValues";
import type { IphoneError } from "@/bindings/IphoneError";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
import type { IphoneSyncProgress } from "@/bindings/IphoneSyncProgress";
import type { IphoneSyncResult } from "@/bindings/IphoneSyncResult";
import type { IphoneSyncStep } from "@/bindings/IphoneSyncStep";
import { useNow } from "@/hooks/use-now";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate, formatNumber } from "@/lib/format";

const MINUTE = 60;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
/**
 * While a sync runs the backend tells how far it is. The state is asked for this often, too (ms), as
 * nobody tells when the iPhone comes or goes.
 */
const POLL = 5_000;
/** How often "4 min ago" is looked at again (ms). */
const CLOCK = 30_000;
const QUERY_KEY = ["iphone"];
/** Sent by the backend with how far the sync is, or `null` once it has ended. */
const SYNC_EVENT = "iphone://sync";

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

/** "Syncing activities 12/40" */
export function progressText({ phase, done, total }: IphoneSyncProgress): string {
  const step = STEPS[phase]();
  return total > 0
    ? t("Syncing {{step}} {{done}}/{{total}}", {
        step,
        done: formatNumber(done),
        total: formatNumber(total),
      })
    : t("Syncing {{step}}…", { step });
}

/** From 0 to 100; `null` if the phase has nothing to count. */
export const percentOf = ({ done, total }: IphoneSyncProgress): number | null =>
  total > 0 ? Math.round((Math.min(done, total) / total) * 100) : null;

function dailyValuesResult(dailyValues: IphoneDailyValues, days: number): string {
  switch (dailyValues) {
    case "sent":
      return days > 0
        ? t("daily values: {{count}} days", { count: days, days: formatNumber(days) })
        : t("daily values not sent yet");
    case "tooOld":
      return t("daily values not sent: RunningMate on this computer is too old");
    case "off":
      return t("daily values not sent: switched off on the iPhone");
    case "failed":
      return t("daily values not all sent, tried again with the next sync");
  }
}

/** "12 from the iPhone, 3 to the iPhone · daily values: 365 days" */
function resultParts({ outcome, counts, dailyValues, days }: IphoneSyncResult): string[] {
  const { sent, received, deleted, failed } = counts;
  const activities = [
    ...(sent + received > 0
      ? [
          t("{{sent}} from the iPhone, {{received}} to the iPhone", {
            sent: formatNumber(sent),
            received: formatNumber(received),
          }),
        ]
      : []),
    ...(deleted > 0 ? [t("{{count}} deleted", { count: deleted })] : []),
    ...(failed > 0 ? [t("{{count}} failed", { count: failed })] : []),
  ].join(", ");
  return [
    ...(outcome === "incomplete" ? [t("not everything was synced")] : []),
    ...(activities ? [activities] : []),
    dailyValuesResult(dailyValues, days),
  ];
}

/** When the last sync was and what came of it, apart from a request that failed. */
export function lastSyncText({ paired, lastResult }: IphoneStatus, now: number): string {
  const lastSync = paired?.lastSync ?? null;
  if (lastResult?.outcome === "interrupted")
    return t("Sync interrupted {{ago}}", { ago: ago(lastResult.finishedAt, now) });
  // Without the time here, that of the iPhone.
  const time = lastSync ?? lastResult?.finishedAt ?? null;
  if (time === null) return t("iPhone paired, not synced yet");
  return [
    t("iPhone synced {{ago}}", { ago: ago(time, now) }),
    ...(lastResult ? resultParts(lastResult) : []),
  ].join(" · ");
}

/** In a few words how the exchange with the paired iPhone stands. Claims no more than is known. */
export function syncTitle(status: IphoneStatus): string {
  const { paired, syncing, syncWanted, lastError, lastResult } = status;
  if (!paired) return t("No iPhone paired");
  if (syncing) return t("Syncing…");
  if (syncWanted) return t("Waiting for the iPhone…");
  if (lastResult?.outcome === "interrupted") return t("Sync interrupted");
  if (lastError || lastResult?.outcome === "incomplete") return t("Not everything was synced");
  if (lastResult) return t("Everything is synced");
  // What came of it is only known until the app is quit.
  return paired.lastSync === null ? t("Not synced yet") : t("Synced");
}

/** Whether the paired iPhone can sync right now; being paired alone doesn't say that. */
export function connectionText({ on, connected, syncWanted }: IphoneStatus): string {
  if (!on) return t("not reachable while switched off");
  if (connected) return t("connected right now");
  return syncWanted
    ? t("not connected: open RunningMate on the iPhone, then the sync begins")
    : t("not connected: RunningMate isn't open on the iPhone, or it is in another Wi-Fi");
}

export type SyncState = {
  text: string;
  /** How far the running sync is, `null` without one; `percent` is `null` if that can't be said. */
  running: { percent: number | null } | null;
  /** Something failed in the last sync; the text says what, unless the next one is running. */
  hasFailed: boolean;
  /** Synced within a day, and the iPhone can sync again. */
  isCurrent: boolean;
  isPaired: boolean;
  hasSynced: boolean;
};

/** How far the exchange with the iPhone has come. */
export function syncState(status: IphoneStatus, now: number): SyncState {
  const { on, paired, lastError, syncing, syncWanted, lastResult } = status;
  if (!paired) {
    return {
      text: t("No iPhone paired"),
      running: null,
      hasFailed: false,
      isCurrent: false,
      isPaired: false,
      hasSynced: false,
    };
  }
  const { lastSync } = paired;
  const synced = lastError
    ? `${failureText(lastError)} · ${ago(lastError.time, now)}`
    : lastSyncText(status, now);
  const hasFailed =
    lastError !== null || (lastResult !== null && lastResult.outcome !== "complete");
  return {
    text: syncing
      ? progressText(syncing)
      : syncWanted
        ? t("Waiting for the iPhone…")
        : on
          ? synced
          : `${synced} · ${t("not reachable while switched off")}`,
    running: syncing && { percent: percentOf(syncing) },
    hasFailed,
    isCurrent: on && !hasFailed && lastSync !== null && now - lastSync < DAY,
    isPaired: true,
    hasSynced: lastSync !== null,
  };
}

/** Nothing until it is known. */
export function useSyncState(): SyncState | null {
  const queryClient = useQueryClient();
  useEffect(() => {
    const unlisten = listen<IphoneSyncProgress | null>(SYNC_EVENT, ({ payload }) => {
      if (payload)
        queryClient.setQueryData<IphoneStatus>(
          QUERY_KEY,
          (status) => status && { ...status, syncing: payload },
        );
      else void queryClient.invalidateQueries({ queryKey: QUERY_KEY });
    });
    return () => {
      void unlisten.then((stop) => stop());
    };
  }, [queryClient]);
  const { data } = useQuery({
    queryKey: QUERY_KEY,
    queryFn: api.iphoneStatus,
    // After an error, such as a locked keychain, it isn't asked for again and again.
    refetchInterval: ({ state }) => (state.status === "error" ? false : POLL),
  });
  const now = useNow(CLOCK);
  return data ? syncState(data, now) : null;
}
