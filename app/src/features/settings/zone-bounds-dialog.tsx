import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useState } from "react";

import type { User } from "@/bindings/User";
import type { ZonesPreview } from "@/bindings/ZonesPreview";
import { DIALOG_BUTTON, DialogFrame } from "@/components/dialog-frame";
import { numberFormat } from "@/components/stepper-format";
import { StepperRow } from "@/components/stepper-row";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { ZONE_COLORS } from "@/features/detail/zone-gradient";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { typedDetail } from "./use-user";
import { validateZones } from "./validation";

type Bounds = [number, number, number, number, number];

/** The upper bounds of the user's own zones; suggested ones until some are saved. */
export function ZoneBoundsDialog({
  user,
  preview,
  onClose,
  onSave,
}: {
  user: User | null;
  preview: ZonesPreview;
  onClose: () => void;
  onSave: (bounds: Bounds) => void;
}) {
  const [bounds, setBounds] = useState<(number | null)[]>(user?.customZones ?? preview.suggested);
  const error = validateZones(bounds.map(typedDetail));
  const valid = error ? null : (bounds as Bounds);
  const [hrMin, hrMax] = [user?.hrMin ?? null, user?.hrMax ?? null];
  // Where zone 1 starts comes from the backend, so the dialog says what the analyses will use.
  const { data: typed } = useQuery({
    queryKey: ["zonePreview", "custom", hrMin, hrMax, valid],
    queryFn: () => api.previewHeartRateZones("custom", hrMin, hrMax, valid),
    enabled: valid !== null,
    placeholderData: keepPreviousData,
  });
  const lowest = (zone: number) => {
    if (zone === 0) return error ? undefined : typed?.zones?.floor;
    const below = bounds[zone - 1];
    return below === null ? undefined : below + 1;
  };

  return (
    <DialogFrame
      open
      onClose={onClose}
      title={t("Own zone limits")}
      description={
        user?.customZones
          ? t("The upper limit of each zone.")
          : t("Suggested: 60 to 100 % of the maximum heart rate. Adjust and save them.")
      }
      className="sm:max-w-[480px]"
      onSubmit={() => {
        if (!valid) return;
        onSave(valid);
        onClose();
      }}
      actions={
        <>
          <Button type="button" variant="outline" className={DIALOG_BUTTON} onClick={onClose}>
            {t("Cancel")}
          </Button>
          <Button type="submit" className={DIALOG_BUTTON} disabled={!valid}>
            {t("Save")}
          </Button>
        </>
      }
    >
      <div className="grid gap-2">
        <Card className="gap-0 divide-y rounded-[18px] px-4 py-0">
          {bounds.map((bound, zone) => {
            const from = lowest(zone);
            return (
              <div key={zone} className="flex items-center gap-2.5">
                <span
                  aria-hidden
                  className="size-3 shrink-0 rounded-[4px]"
                  style={{ background: ZONE_COLORS[zone] }}
                />
                <div className="min-w-0 flex-1">
                  <StepperRow
                    isInCard
                    name={t("Zone {{zone}}", { zone: zone + 1 })}
                    detail={
                      from === undefined ? undefined : t("from {{bpm}} bpm to", { bpm: from })
                    }
                    value={bound}
                    step={1}
                    unit={t("bpm")}
                    format={numberFormat()}
                    onChange={(value) =>
                      setBounds(bounds.map((other, i) => (i === zone ? value : other)))
                    }
                  />
                </div>
              </div>
            );
          })}
        </Card>
        {error && (
          <p role="alert" className="text-[13px] text-destructive">
            {t(error)}
          </p>
        )}
      </div>
    </DialogFrame>
  );
}
