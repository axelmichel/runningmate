import { useMutation } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { FormSection } from "@/components/form-parts";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { useImportRuns } from "@/features/import/use-import-runs";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { DoneButton } from "./range-dialog";
import { RangeFields } from "./range-fields";
import type { Garmin } from "./use-garmin";

const FIELD = "h-11 rounded-[13px] bg-card px-3 text-[15px] md:text-[15px]";
const CARD = "gap-3 rounded-[18px] px-4 py-3.5";

/** Asks for the account, then for the code if Garmin sends one. */
function SignInDialog({ onClose, onSignedIn }: { onClose: () => void; onSignedIn: () => void }) {
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [code, setCode] = useState("");
  const [needsCode, setNeedsCode] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const signIn = useMutation({
    mutationFn: () => api.garminSignIn(username, password),
    onSuccess: (result) => {
      setError(null);
      if (result.status === "needsCode") setNeedsCode(true);
      else onSignedIn();
    },
    onError: (e) => setError(String(e)),
  });
  const submitCode = useMutation({
    mutationFn: () => api.garminSubmitCode(code),
    onSuccess: onSignedIn,
    onError: (e) => setError(String(e)),
  });
  const busy = signIn.isPending || submitCode.isPending;
  const canSubmit =
    !busy && (needsCode ? code.trim() !== "" : username.trim() !== "" && !!password);

  return (
    <DialogFrame
      open
      onClose={onClose}
      title={t("Sign in to Garmin Connect")}
      className="sm:max-w-[440px]"
      onSubmit={() => {
        if (!canSubmit) return;
        if (needsCode) submitCode.mutate();
        else signIn.mutate();
      }}
      actions={
        <>
          <Button type="button" variant="outline" className={DIALOG_BUTTON} onClick={onClose}>
            {t("Cancel")}
          </Button>
          <Button type="submit" className={DIALOG_BUTTON} disabled={!canSubmit}>
            {busy ? t("Signing in…") : needsCode ? t("Confirm") : t("Sign in")}
          </Button>
        </>
      }
    >
      <div className="grid gap-4">
        {needsCode ? (
          <div className="grid gap-1.5">
            <Label htmlFor="garmin-code">{t("Verification code")}</Label>
            <Input
              id="garmin-code"
              inputMode="numeric"
              autoComplete="one-time-code"
              autoFocus
              className={FIELD}
              value={code}
              onChange={(e) => setCode(e.target.value)}
            />
            <p className="text-[13px] leading-[18px] text-muted-foreground">
              {t("Garmin sent a code to your e-mail or authenticator app.")}
            </p>
          </div>
        ) : (
          <>
            <div className="grid gap-1.5">
              <Label htmlFor="garmin-user">{t("E-mail address")}</Label>
              <Input
                id="garmin-user"
                type="email"
                autoComplete="username"
                autoFocus
                className={FIELD}
                value={username}
                onChange={(e) => setUsername(e.target.value)}
              />
            </div>
            <div className="grid gap-1.5">
              <Label htmlFor="garmin-password">{t("Password")}</Label>
              <Input
                id="garmin-password"
                type="password"
                autoComplete="current-password"
                className={FIELD}
                value={password}
                onChange={(e) => setPassword(e.target.value)}
              />
            </div>
            <p className="text-[13px] leading-[18px] text-muted-foreground">
              {t(
                "Your password is only sent to Garmin. RunningMate keeps a sign-in token in the system keychain, not the password.",
              )}
            </p>
          </>
        )}
        {error && (
          <p role="alert" className="text-[13px] break-words text-destructive">
            {error}
          </p>
        )}
      </div>
    </DialogFrame>
  );
}

/** The account, and what is imported and uploaded. */
function SetUpDialog({ garmin, onClose }: { garmin: Garmin; onClose: () => void }) {
  const isBusy = useImportRuns().running !== null;
  const signOut = useMutation({
    mutationFn: api.garminSignOut,
    onSuccess: () => {
      garmin.onAccountChanged();
      onClose();
    },
    onError: (e) => toast.error(String(e)),
  });
  return (
    <DialogFrame
      open
      onClose={onClose}
      title={t("Garmin Connect")}
      actions={<DoneButton onClick={onClose} />}
    >
      <div className="grid gap-4">
        <FormSection title={t("Account")}>
          <Card className={`${CARD} flex-row items-center justify-between`}>
            <span className="text-muted-foreground">{t("Signed in to Garmin Connect.")}</span>
            <Button
              size="xl"
              variant="outline"
              className="text-sm"
              disabled={isBusy || signOut.isPending}
              onClick={() => signOut.mutate()}
            >
              {t("Sign out")}
            </Button>
          </Card>
        </FormSection>
        <FormSection title={t("Import from Garmin Connect")}>
          <Card className={CARD}>
            <RangeFields
              id="garmin-import"
              value={garmin.range}
              onChange={garmin.setRange}
              disabled={isBusy}
              hint={t(
                "Optional; without dates everything since the last sync. Newest activities are imported first.",
              )}
            />
          </Card>
        </FormSection>
        <FormSection title={t("Upload to Garmin Connect")}>
          <Card className={CARD}>
            <div className="grid gap-1.5">
              <Label htmlFor="garmin-since">{t("Activities since")}</Label>
              <Input
                id="garmin-since"
                type="date"
                className="w-44"
                value={garmin.since}
                disabled={isBusy}
                onChange={(e) => garmin.setSince(e.target.value)}
              />
            </div>
            <p className="text-[13px] leading-[18px] text-muted-foreground">
              {t(
                "Uploads activities that didn't come from Garmin and aren't on your account yet, e.g. ones recorded with another app. Garmin skips activities it already has.",
              )}
            </p>
          </Card>
        </FormSection>
      </div>
    </DialogFrame>
  );
}

/** Signs in to Garmin Connect, or sets up what is exchanged once that is done. */
export function GarminDialog({ garmin, onClose }: { garmin: Garmin; onClose: () => void }) {
  return garmin.isSignedIn ? (
    <SetUpDialog garmin={garmin} onClose={onClose} />
  ) : (
    <SignInDialog
      onClose={onClose}
      onSignedIn={() => {
        garmin.onAccountChanged();
        onClose();
      }}
    />
  );
}
