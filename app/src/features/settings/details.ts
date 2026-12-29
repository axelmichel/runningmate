import type { User } from "@/bindings/User";
import type { ZonesPreview } from "@/bindings/ZonesPreview";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { t, tk } from "@/i18n";
import { formatDate, formatNumber } from "@/lib/format";

import { NOBODY, typedDetail, type Details } from "./use-user";
import { BELOW_MAXIMUM, validateHeartRates, validateProfile, validateVo2max } from "./validation";

/** What is entered on its own; the zones have a part of the page for themselves. */
export type DetailKey = Exclude<keyof Details, "zoneMethod" | "customZones">;

type Info = {
  label: string;
  /** What it is good for, briefly and in the dialog; translation keys. */
  use: string;
  why: string;
  /** How a number is entered; `first` is where the buttons begin without one. */
  number?: { unit: string; step: number; decimals: number; first: number };
};

export const DETAILS: Record<DetailKey, Info> = {
  birthday: {
    label: tk("Birthday"),
    use: tk("For your zones and the comparison of your VO2max"),
    why: tk("Your age gives your default maximum heart rate and rates your cardio fitness."),
  },
  gender: {
    label: tk("Sex"),
    use: tk("For your zones and the comparison of your VO2max"),
    why: tk(
      "Compares your cardio fitness with people of your age and sex, and gives your default maximum heart rate.",
    ),
  },
  weight: {
    label: tk("Weight"),
    use: tk("For calories and power"),
    why: tk(
      "For the calories and power of activities that are imported or recomputed from now on.",
    ),
    number: { unit: "kg", step: 0.1, decimals: 1, first: 70 },
  },
  hrMax: {
    label: tk("Maximum heart rate"),
    use: tk("For zones and training effect"),
    why: tk("Your zones and the training effect are based on it."),
    number: { unit: tk("bpm"), step: 1, decimals: 0, first: 180 },
  },
  hrMin: {
    label: tk("Minimum heart rate"),
    use: tk("Zone 1 starts there"),
    why: tk("Zone 1 starts there, except with Karvonen. It isn't your resting heart rate."),
    number: { unit: tk("bpm"), step: 1, decimals: 0, first: 90 },
  },
  name: {
    label: tk("Name"),
    use: "",
    why: tk("It stays on this computer."),
  },
  height: {
    label: tk("Height"),
    use: "",
    why: tk("It stays on this computer."),
    number: { unit: "cm", step: 1, decimals: 0, first: 175 },
  },
  vo2max: {
    label: tk("Own VO2max"),
    use: "",
    why: tk(
      "Used where neither Apple Health nor Garmin has a recent one and none can be estimated.",
    ),
    number: { unit: "ml/kg/min", step: 0.5, decimals: 1, first: 40 },
  },
};

export const GENDER_LABELS = {
  female: tk("Female"),
  male: tk("Male"),
  none: tk("Not specified"),
} as const;

/** Whole years on `today` for a "YYYY-MM-DD" birthday, as `age_on` in Rust. */
export function ageOn(birthday: string, today: Date): number | null {
  const born = parseLocalDay(birthday);
  if (!born) return null;
  const isBefore =
    today.getMonth() < born.getMonth() ||
    (today.getMonth() === born.getMonth() && today.getDate() < born.getDate());
  return today.getFullYear() - born.getFullYear() - (isBefore ? 1 : 0);
}

/** What counts for a heart rate that wasn't entered, and why. */
function defaultText(key: DetailKey, preview: ZonesPreview | undefined): string | null {
  if (!preview) return null;
  if (key === "hrMin")
    return t("Without an entry {{bpm}} bpm: half of the maximum heart rate.", {
      bpm: preview.defaultMin,
    });
  if (key !== "hrMax") return null;
  return preview.defaultSource === "ageAndSex"
    ? t("Without an entry {{bpm}} bpm: from your age and sex.", { bpm: preview.defaultMax })
    : t("Without an entry {{bpm}} bpm: birthday or sex is missing.", { bpm: preview.defaultMax });
}

/** A detail as a row shows it; `value` is `null` without one. */
export function detailRow(
  key: DetailKey,
  user: User | null,
  preview: ZonesPreview | undefined,
  today: Date,
): { label: string; detail?: string; value: string | null } {
  const { label, use, number } = DETAILS[key];
  // 0 is no value, as earlier versions stored it.
  const value = user?.[key] || null;
  const row = { label: t(label), detail: use ? t(use) : undefined };
  if (value === null) return { ...row, detail: defaultText(key, preview) ?? row.detail, value };
  if (key === "gender") return { ...row, value: t(GENDER_LABELS[value as "female" | "male"]) };
  if (key === "birthday") {
    const age = ageOn(String(value), today);
    return {
      ...row,
      detail: age === null ? row.detail : t("{{count}} years old", { count: age }),
      value: formatDate(parseLocalDay(String(value))!.getTime() / 1000),
    };
  }
  if (!number) return { ...row, value: String(value) };
  const decimals = Number.isInteger(value) ? 0 : number.decimals;
  return { ...row, value: `${formatNumber(Number(value), decimals)} ${t(number.unit)}` };
}

/** Why `text` can't be saved as this detail; a translation key, `null` if it can. Empty removes it. */
export function detailError(
  key: DetailKey,
  text: string,
  user: User | null,
  defaultMax?: number,
): string | null {
  const { hrMin, hrMax } = user ?? NOBODY;
  switch (key) {
    case "birthday":
    case "weight":
    case "height": {
      const empty = { name: "", weight: "", height: "", birthday: "" };
      return validateProfile({ ...empty, [key]: text })[key] ?? null;
    }
    case "hrMin":
      return (
        validateHeartRates({ hrMin: text, hrMax: typedDetail(hrMax) }, defaultMax).hrMin ?? null
      );
    case "hrMax": {
      const errors = validateHeartRates({ hrMin: typedDetail(hrMin), hrMax: text }, defaultMax);
      if (errors.hrMax) return errors.hrMax;
      return errors.hrMin === BELOW_MAXIMUM
        ? tk("Must be above the minimum heart rate.")
        : (errors.hrMin ?? null);
    }
    case "vo2max":
      return validateVo2max(text);
    default:
      return null;
  }
}
