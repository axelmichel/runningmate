import { keepPreviousData, useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import type { User } from "@/bindings/User";
import type { ZoneMethod } from "@/bindings/ZoneMethod";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { RadioGroup, RadioGroupItem } from "@/components/ui/radio-group";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";

import { heartRate, validateHeartRates, validateZones, type HeartRates } from "./validation";
import { invalidateZones, zoneRanges } from "./zones";

const ZONE_COLORS = ["#35193e", "#701f57", "#ad1759", "#f37651", "#f6b48f"];

const METHODS: [ZoneMethod, string, string][] = [
  [
    "custom",
    tk("Custom"),
    tk("Enter the upper bound of each zone yourself; zone 1 starts at the minimum heart rate."),
  ],
  [
    "percentMax",
    tk("Percent of maximum heart rate"),
    tk(
      "60, 70, 80, 90 and 100 % of the maximum heart rate; zone 1 starts at the minimum heart rate.",
    ),
  ],
  [
    "karvonen",
    tk("Karvonen (heart-rate reserve)"),
    tk(
      "The same shares of the range between your resting heart rate from Apple Health and the maximum, added to the resting heart rate; zone 1 starts at 50 %. The minimum isn’t used.",
    ),
  ],
];

const ROW = "grid grid-cols-[1rem_6rem_1fr_6rem] items-center gap-3";

/** Minimum and maximum heart rate, zone method, zone upper bounds and VO2max. */
export function ZonesFormView({ user }: { user: User }) {
  const queryClient = useQueryClient();
  // Only what was edited: the iPhone can change the other one while the form is open.
  const [edits, setEdits] = useState<Partial<HeartRates>>({});
  const rates: HeartRates = {
    hrMin: user.hrMin?.toString() ?? "",
    hrMax: user.hrMax?.toString() ?? "",
    ...edits,
  };
  const [method, setMethod] = useState<ZoneMethod>(user.zoneMethod);
  const custom = method === "custom";
  const [zones, setZones] = useState<string[] | null>(null);
  const [vo2max, setVo2max] = useState(user.vo2max?.toString() ?? "");

  const typed = zones ?? user.customZones?.map(String);
  const bounds = custom && typed && !validateZones(typed) ? typed.map(Number) : null;
  const [hrMin, hrMax] = [heartRate(rates.hrMin), heartRate(rates.hrMax)];
  // The zones come from the backend, so the form shows what the analyses will use. While something
  // can't be right, it goes on showing what came before.
  const { data: preview, isPlaceholderData } = useQuery({
    queryKey: ["zonePreview", method, hrMin, hrMax, bounds],
    queryFn: () => api.previewHeartRateZones(method, hrMin, hrMax, bounds),
    enabled: Object.keys(validateHeartRates(rates)).length === 0,
    placeholderData: keepPreviousData,
  });
  const values = typed ?? preview?.suggested.map(String) ?? ["", "", "", "", ""];
  const rateErrors = validateHeartRates(rates, preview?.defaultMax);
  const error = custom ? validateZones(values) : null;
  const vo2 = vo2max.trim() === "" ? 0 : Number(vo2max);
  const vo2Invalid = !(vo2 >= 0 && vo2 <= 100);
  const blocked =
    Boolean(error) ||
    Object.keys(rateErrors).length > 0 ||
    vo2Invalid ||
    // Suggested bounds could still be those of another maximum.
    !preview ||
    isPlaceholderData;

  const save = useMutation({
    mutationFn: () =>
      api.saveHeartRateZones({
        vo2max: vo2,
        hrMin,
        hrMax,
        method,
        zones: custom
          ? (values.map(Number) as [number, number, number, number, number])
          : undefined,
      }),
    onSuccess: (saved) => {
      queryClient.setQueryData(["user"], saved);
      setEdits({});
      invalidateZones(queryClient);
      toast.success(t("Heart-rate zones saved"));
    },
    onError: (e) => toast.error(t("Could not save: {{error}}", { error: String(e) })),
  });

  // Own bounds that can't be right have no zones.
  const shown = error ? null : preview?.zones;
  const startsAtEnd =
    method !== "karvonen" && preview && shown != null && shown.floor < preview.range.min;

  const fields: { key: keyof HeartRates; label: string; bpm?: number; origin?: string }[] = [
    {
      key: "hrMin",
      label: t("Minimum heart rate (bpm)"),
      bpm: preview?.defaultMin,
      origin:
        preview &&
        t("Without an entry {{bpm}} bpm: half of the maximum heart rate.", {
          bpm: preview.defaultMin,
        }),
    },
    {
      key: "hrMax",
      label: t("Maximum heart rate (bpm)"),
      bpm: preview?.defaultMax,
      origin:
        preview &&
        (preview.defaultSource === "ageAndSex"
          ? t("Without an entry {{bpm}} bpm: from your age and sex.", { bpm: preview.defaultMax })
          : t("Without an entry {{bpm}} bpm: birthday or sex is missing in the profile.", {
              bpm: preview.defaultMax,
            })),
    },
  ];

  return (
    <form
      className="grid max-w-md gap-4"
      onSubmit={(event) => {
        event.preventDefault();
        if (!blocked) save.mutate();
      }}
    >
      <div className="grid gap-4 sm:grid-cols-2">
        {fields.map(({ key, label, bpm, origin }) => (
          <div key={key} className="grid content-start gap-1.5">
            <Label htmlFor={`zones-${key}`}>{label}</Label>
            <Input
              id={`zones-${key}`}
              type="number"
              value={rates[key]}
              placeholder={bpm?.toString()}
              aria-invalid={Boolean(rateErrors[key])}
              onChange={(event) => setEdits({ ...edits, [key]: event.target.value })}
            />
            <p className="text-xs text-muted-foreground">{origin}</p>
            {rateErrors[key] && <p className="text-xs text-destructive">{t(rateErrors[key])}</p>}
          </div>
        ))}
      </div>
      <div className="grid gap-2">
        <Label>{t("Method")}</Label>
        <RadioGroup value={method} onValueChange={(value) => setMethod(value as ZoneMethod)}>
          {METHODS.map(([value, label, hint]) => (
            <div key={value} className="flex items-start gap-2">
              <RadioGroupItem value={value} id={`zone-method-${value}`} className="mt-0.5" />
              <div className="grid gap-0.5">
                <Label htmlFor={`zone-method-${value}`} className="font-normal">
                  {t(label)}
                </Label>
                <p className="text-xs text-muted-foreground">{t(hint)}</p>
              </div>
            </div>
          ))}
        </RadioGroup>
      </div>
      {custom ? (
        <>
          {user.customZones == null && (
            <p className="text-sm text-muted-foreground">
              {t("Suggested: 60–100 % of the maximum heart rate above. Adjust and save them.")}
            </p>
          )}
          {values.map((value, i) => {
            const lower = i === 0 ? shown?.floor : Number(values[i - 1]) + 1;
            return (
              <div key={i} className={ROW}>
                <span className="size-3 rounded-full" style={{ backgroundColor: ZONE_COLORS[i] }} />
                <Label htmlFor={`zone-${i}`}>{t("Zone {{zone}}", { zone: i + 1 })}</Label>
                <span className="text-sm text-muted-foreground tabular-nums">
                  {lower !== undefined && Number.isFinite(lower) ? `${lower} –` : ""}
                </span>
                <Input
                  id={`zone-${i}`}
                  type="number"
                  value={value}
                  onChange={(event) => {
                    const next = [...values];
                    next[i] = event.target.value;
                    setZones(next);
                  }}
                />
              </div>
            );
          })}
          {error && <p className="text-xs text-destructive">{t(error)}</p>}
        </>
      ) : (
        shown &&
        zoneRanges(shown.floor, shown.upper).map(([lower, upper], i) => (
          <div key={i} className={ROW}>
            <span className="size-3 rounded-full" style={{ backgroundColor: ZONE_COLORS[i] }} />
            <span className="text-sm font-medium">{t("Zone {{zone}}", { zone: i + 1 })}</span>
            <span className="text-sm text-muted-foreground tabular-nums">{`${lower} –`}</span>
            <span className="text-sm tabular-nums">{upper}</span>
          </div>
        ))
      )}
      {startsAtEnd && (
        <p className="text-xs text-muted-foreground">
          {t("Zone 1 ends below your minimum heart rate, so it only starts at its end.")}
        </p>
      )}
      {!custom && preview && (
        <p className="text-xs text-muted-foreground">
          {method === "percentMax"
            ? t("Calculated from the heart rates above; the zones change with them.")
            : preview.resting.source === "appleHealth"
              ? t("Calculated with your last resting heart rate from Apple Health, {{bpm}} bpm.", {
                  bpm: preview.resting.bpm,
                })
              : t(
                  "Calculated with a resting heart rate of {{bpm}} bpm: no usable one from Apple Health.",
                  { bpm: preview.resting.bpm },
                )}
        </p>
      )}
      <div className={ROW}>
        <span />
        <Label htmlFor="vo2max">VO2max</Label>
        <span />
        <Input
          id="vo2max"
          type="number"
          step="0.1"
          value={vo2max}
          aria-invalid={vo2Invalid}
          onChange={(e) => setVo2max(e.target.value)}
        />
      </div>
      <div>
        <Button type="submit" disabled={blocked || save.isPending}>
          {t("Save")}
        </Button>
      </div>
    </form>
  );
}
