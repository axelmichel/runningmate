import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Unplug } from "lucide-react";
import { useState } from "react";

import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import type { IphoneError } from "@/bindings/IphoneError";
import type { IphoneRequest } from "@/bindings/IphoneRequest";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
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
import { Checkbox } from "@/components/ui/checkbox";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Progress } from "@/components/ui/progress";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { dailyValuesStored } from "@/features/settings/daily-values-text";
import { useNow } from "@/hooks/use-now";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate, formatDateTime } from "@/lib/format";
import { cn } from "@/lib/utils";

import { CODE_LENGTH, codeDigits, needsPolling } from "./iphone-code";
import { failureText, lastSyncText, percentOf, progressText } from "./sync-state";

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
      className="grid max-w-sm gap-3"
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
          className="w-40 text-center font-mono text-lg tracking-[0.3em]"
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
      <div>
        <Button type="submit" disabled={checking || code.length !== CODE_LENGTH}>
          {checking ? t("Checking the code…") : t("Connect")}
        </Button>
      </div>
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
  if (!syncing) return <p className="text-sm">{lastSyncText(status, now)}</p>;
  const percent = percentOf(syncing);
  return (
    <div className="grid gap-2 text-sm">
      <p>{progressText(syncing)}</p>
      <Progress value={percent} className={cn(percent === null && "animate-pulse")} />
    </div>
  );
}

/** How many daily values are stored here, as of when and up to which day. */
function StoredDailyValues({ info }: { info: DailyValuesInfo }) {
  const last = info.last === null ? null : parseLocalDay(info.last);
  return (
    <div className="grid gap-0.5 border-t pt-4 text-sm">
      <span className="font-medium">{t("Daily values from the iPhone")}</span>
      <span className="text-muted-foreground">{dailyValuesStored(info)}</span>
      {last && (
        <span className="text-muted-foreground">
          {t("Last day: {{date}}", { date: formatDate(last.getTime() / 1000) })}
        </span>
      )}
    </div>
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

/** The switch, then the paired iPhone or the way to pair one. */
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
    <div className="grid gap-4">
      <div className="grid gap-2">
        <div className="flex items-center gap-2">
          <Checkbox
            id="iphone-on"
            checked={on}
            disabled={busy}
            onCheckedChange={(checked) => onSwitch(checked === true)}
          />
          <Label htmlFor="iphone-on">{t("Allow the connection with an iPhone")}</Label>
        </div>
        <p className="text-xs text-muted-foreground">
          {t(
            "While this is on and RunningMate is open, your iPhone finds this Mac in the same Wi-Fi. The connection is encrypted, and only the iPhone paired here gets data.",
          )}
        </p>
      </div>

      {paired ? (
        <div className="flex items-center justify-between gap-3 border-t pt-4 text-sm">
          <div className="grid gap-0.5">
            <span className="font-medium">{paired.name}</span>
            <span className="text-muted-foreground">
              {t("Paired since {{date}}", { date: formatDate(paired.pairedAt) })}
              {!on && ` · ${t("not reachable while switched off")}`}
            </span>
          </div>
          <Button
            variant="ghost"
            size="sm"
            disabled={busy}
            onClick={() => (hasDailyValues ? setConfirming(true) : onDisconnect(false))}
          >
            <Unplug />
            {t("Disconnect")}
          </Button>
          <DisconnectDialog
            open={confirming}
            onOpenChange={setConfirming}
            onDisconnect={onDisconnect}
          />
        </div>
      ) : (
        on && (
          <div className="grid gap-3 border-t pt-4">
            {request ? (
              <CodeForm key={request.id} request={request} />
            ) : (
              <>
                {failure && <Failure failure={failure} />}
                <p className="text-sm text-muted-foreground">
                  {t(
                    "Waiting for an iPhone. Choose to connect a Mac in RunningMate on the iPhone; the code it shows is entered here.",
                  )}
                </p>
              </>
            )}
          </div>
        )
      )}
      {paired && <SyncStatus status={status} />}
      {lastError && <SyncFailure error={lastError} />}
      {dailyValues && (paired || hasDailyValues) && <StoredDailyValues info={dailyValues} />}
      {error != null && (
        <p role="alert" className="text-xs break-words text-destructive">
          {String(error)}
        </p>
      )}
    </div>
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
