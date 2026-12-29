import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";

import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import type { IphoneError } from "@/bindings/IphoneError";
import type { IphoneRequest } from "@/bindings/IphoneRequest";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
import { FactCard, SwitchRow } from "@/components/form-parts";
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/components/ui/alert-dialog";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Progress } from "@/components/ui/progress";
import { SectionHead } from "@/features/calendar/section";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { dailyValuesStored } from "@/features/settings/daily-values-text";
import { useNow } from "@/hooks/use-now";
import { t, withLabel } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate, formatDateTime } from "@/lib/format";
import { cn } from "@/lib/utils";

import { CODE_LENGTH, codeDigits, needsPolling } from "./iphone-code";
import { failureText, lastSyncText, percentOf, progressText, syncTitle } from "./sync-state";
import { SyncWave } from "./sync-wave";

const QUERY_KEY = ["iphone"];
/** An iPhone asks and confirms on its own, so the panel looks again this often (ms). */
const POLL = 1500;

function CodeForm({ request }: { request: IphoneRequest }) {
  const queryClient = useQueryClient();
  const [code, setCode] = useState("");
  const enter = useMutation({
    mutationFn: () => api.iphoneEnterCode(request.id, code),
    onSettled: () => queryClient.invalidateQueries({ queryKey: QUERY_KEY }),
    onSuccess: () => setCode(""),
  });
  const checking = request.checking || enter.isPending;

  return (
    <form
      className="grid gap-3"
      onSubmit={(event) => {
        event.preventDefault();
        enter.mutate();
      }}
    >
      <p className="text-sm">
        {t("“{{name}}” wants to connect. Enter the code it shows.", { name: request.name })}
      </p>
      <div className="grid gap-1.5">
        <Label htmlFor="iphone-code">{t("Code")}</Label>
        <Input
          id="iphone-code"
          className="h-12 rounded-[13px] text-center font-mono text-lg tracking-[0.3em] md:text-lg"
          inputMode="numeric"
          autoComplete="off"
          autoFocus
          disabled={checking}
          value={code}
          onChange={(e) => setCode(codeDigits(e.target.value))}
        />
      </div>
      {!checking && request.wrongCode && (
        <p role="alert" className="text-xs text-destructive">
          {t("Wrong code. {{count}} tries left.", { count: request.triesLeft })}
        </p>
      )}
      {enter.error && (
        <p role="alert" className="text-xs break-words text-destructive">
          {String(enter.error)}
        </p>
      )}
      <Button
        type="submit"
        size="xl"
        className="h-12"
        disabled={checking || code.length !== CODE_LENGTH}
      >
        {checking ? t("Checking the code…") : t("Connect")}
      </Button>
    </form>
  );
}

function Failure({ failure }: { failure: NonNullable<IphoneStatus["failure"]> }) {
  return (
    <p role="alert" className="text-sm text-destructive">
      {failure === "expired"
        ? t("The code has expired. Create a new one on the iPhone.")
        : t("The code was wrong too often. Create a new one on the iPhone.")}
    </p>
  );
}

/** The request of the last sync that failed. */
function SyncFailure({ error }: { error: IphoneError }) {
  return (
    <div role="alert" className="grid gap-0.5 text-sm">
      <p className="break-words text-destructive">{failureText(error)}</p>
      <p className="text-xs break-words text-muted-foreground">
        {`${formatDateTime(error.time)} · ${error.path} · ${error.status}`}
      </p>
    </div>
  );
}

/** How far the running sync is, or what came of the last one. */
function SyncStatus({ status }: { status: IphoneStatus }) {
  const now = useNow(30_000);
  const { syncing } = status;
  if (!syncing) return <p>{lastSyncText(status, now)}</p>;
  const percent = percentOf(syncing);
  return (
    <div className="grid gap-2">
      <p>{progressText(syncing)}</p>
      <Progress value={percent} className={cn(percent === null && "animate-pulse")} />
    </div>
  );
}

/** What goes in which direction; the daily values with how many are stored here. */
function Exchanged({ info }: { info: DailyValuesInfo | undefined }) {
  const last = info?.last ? parseLocalDay(info.last) : null;
  const both = t("in both directions");
  return (
    <>
      <SectionHead title={t("What is synced")} />
      <FactCard
        label={t("What is synced")}
        facts={[
          { name: t("Activities"), value: both },
          { name: t("Daily values"), value: t("from the iPhone") },
          { name: t("Details and zones"), value: both },
          { name: t("Goals and training"), value: both },
          { name: t("Shoes and bikes"), value: both },
          { name: t("Segments"), value: t("to the iPhone") },
        ]}
      />
      <div className="grid gap-1 text-[13px] leading-[19px] text-muted-foreground">
        <p>{t("Daily values, and your details, only as far as you allow it on the iPhone.")}</p>
        {info && (
          <p>
            {withLabel(t("Daily values from the iPhone"), dailyValuesStored(info))}
            {last && ` · ${t("Last day: {{date}}", { date: formatDate(last.getTime() / 1000) })}`}
          </p>
        )}
      </div>
    </>
  );
}

/** Asks what becomes of the daily values when the iPhone that sent them is disconnected. */
function DisconnectDialog({
  open,
  onOpenChange,
  onDisconnect,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onDisconnect: (deletesDailyValues: boolean) => void;
}) {
  return (
    <AlertDialog open={open} onOpenChange={onOpenChange}>
      <AlertDialogContent>
        <AlertDialogHeader>
          <AlertDialogTitle>{t("Disconnect the iPhone?")}</AlertDialogTitle>
          <AlertDialogDescription>
            {t(
              "The daily values it sent are stored on this computer. Keep them, or delete them too? Activities stay either way.",
            )}
          </AlertDialogDescription>
        </AlertDialogHeader>
        <AlertDialogFooter>
          <AlertDialogCancel>{t("Cancel")}</AlertDialogCancel>
          <AlertDialogAction variant="outline" onClick={() => onDisconnect(false)}>
            {t("Disconnect")}
          </AlertDialogAction>
          <AlertDialogAction variant="destructive" onClick={() => onDisconnect(true)}>
            {t("Disconnect and delete")}
          </AlertDialogAction>
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  );
}

/** How it stands with the iPhone and the way to pair one, then what is exchanged with it. */
export function IphonePanelView({
  status,
  dailyValues,
  busy,
  error,
  onSwitch,
  onDisconnect,
}: {
  status: IphoneStatus;
  /** Nothing until it is known. */
  dailyValues: DailyValuesInfo | undefined;
  busy: boolean;
  error: unknown;
  onSwitch: (on: boolean) => void;
  onDisconnect: (deletesDailyValues: boolean) => void;
}) {
  const [confirming, setConfirming] = useState(false);
  const { on, paired, request, failure, lastError } = status;
  const hasDailyValues = (dailyValues?.days ?? 0) > 0;
  return (
    <>
      <Card className="gap-3.5 rounded-[18px] px-4 pt-[18px] pb-4">
        <SyncWave isConnected={on && paired !== null} />
        <div aria-live="polite" className="grid gap-0.5 text-center">
          <h2 className="text-base leading-[21px] font-semibold">{syncTitle(status)}</h2>
          <div className="grid gap-1 text-[13px] leading-[18px] text-muted-foreground">
            {paired && <SyncStatus status={status} />}
            {paired && (
              <p>
                <span data-private>{paired.name}</span>
                {` · ${t("Paired since {{date}}", { date: formatDate(paired.pairedAt) })}`}
                {!on && ` · ${t("not reachable while switched off")}`}
              </p>
            )}
          </div>
        </div>
        {lastError && <SyncFailure error={lastError} />}
        {paired ? (
          <>
            <div className="grid grid-cols-[minmax(0,1fr)_auto] gap-2">
              {/* The iPhone starts every exchange (ADR-0009). */}
              <Button size="xl" className="h-12" disabled aria-describedby="iphone-starts">
                {t("Sync now")}
              </Button>
              <Button
                size="xl"
                variant="outline"
                className="h-12 font-medium"
                disabled={busy}
                onClick={() => (hasDailyValues ? setConfirming(true) : onDisconnect(false))}
              >
                {t("Disconnect")}
              </Button>
            </div>
            <p
              id="iphone-starts"
              className="text-center text-[13px] leading-[18px] text-muted-foreground"
            >
              {t("The iPhone starts every sync: open RunningMate there, or tap Sync now.")}
            </p>
          </>
        ) : !on ? (
          <Button size="xl" className="h-12" disabled={busy} onClick={() => onSwitch(true)}>
            {t("Pair")}
          </Button>
        ) : request ? (
          <CodeForm key={request.id} request={request} />
        ) : (
          <>
            {failure && <Failure failure={failure} />}
            <p className="text-center text-muted-foreground">
              {t(
                "Waiting for an iPhone. Choose to connect a Mac in RunningMate on the iPhone; the code it shows is entered here.",
              )}
            </p>
          </>
        )}
        {error != null && (
          <p role="alert" className="text-xs break-words text-destructive">
            {String(error)}
          </p>
        )}
      </Card>
      <Card className="rounded-[18px] px-4 py-0.5">
        <SwitchRow
          label={t("Allow the connection with an iPhone")}
          detail={t(
            "While this is on and RunningMate is open, your iPhone finds this Mac in the same Wi-Fi. The connection is encrypted, and only the iPhone paired here gets data.",
          )}
          isOn={on}
          disabled={busy}
          onChange={onSwitch}
        />
      </Card>
      {/* The values stay after disconnecting. */}
      <Exchanged info={paired || hasDailyValues ? dailyValues : undefined} />
      <DisconnectDialog
        open={confirming}
        onOpenChange={setConfirming}
        onDisconnect={onDisconnect}
      />
    </>
  );
}

/** The iPhone app: pair it with the code it shows, and disconnect it. */
export function IphonePanel() {
  const queryClient = useQueryClient();
  const status = useQuery({
    queryKey: QUERY_KEY,
    queryFn: api.iphoneStatus,
    refetchInterval: ({ state }) => (needsPolling(state.data) ? POLL : false),
  });
  const dailyValues = useQuery({ queryKey: ["dailyValues"], queryFn: api.dailyValuesInfo });
  const refresh = () => queryClient.invalidateQueries({ queryKey: QUERY_KEY });
  const turn = useMutation({ mutationFn: api.iphoneSwitch, onSettled: refresh });
  const disconnect = useMutation({ mutationFn: api.iphoneDisconnect, onSettled: refresh });

  if (!status.data) {
    return status.error ? (
      <p role="alert" className="text-xs break-words text-destructive">
        {String(status.error)}
      </p>
    ) : null;
  }
  return (
    <IphonePanelView
      status={status.data}
      dailyValues={dailyValues.data}
      busy={turn.isPending || disconnect.isPending}
      error={turn.error ?? disconnect.error}
      onSwitch={(on) => turn.mutate(on)}
      onDisconnect={(deletes) => disconnect.mutate(deletes)}
    />
  );
}
