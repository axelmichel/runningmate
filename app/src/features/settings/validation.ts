import type { Gender } from "@/bindings/Gender";
import type { UserInput } from "@/bindings/UserInput";
import { t, tk } from "@/i18n";
import { formatNumber } from "@/lib/format";

/** Messages are translation keys; forms show them with `t()`. */

/** Checks for the settings forms. Each returns a message per invalid field (empty when valid). */

export type ProfileForm = {
  name: string;
  weight: string;
  height: string;
  birthday: string;
};

export type Errors<T> = Partial<Record<keyof T, string>>;

const number = (value: string) => (value.trim() === "" ? Number.NaN : Number(value));

/** "YYYY-MM-DD" for a real day that isn't in the future, the format it is stored in. */
export function isBirthday(value: string, today = new Date()): boolean {
  const match = value.trim().match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!match) return false;
  const [year, month, day] = [Number(match[1]), Number(match[2]), Number(match[3])];
  const date = new Date(year, month - 1, day);
  return (
    date.getFullYear() === year &&
    date.getMonth() === month - 1 &&
    date.getDate() === day &&
    date < today &&
    year > 1900
  );
}

/** Every field can be empty; what is entered has to be right. */
export function validateProfile(form: ProfileForm): Errors<ProfileForm> {
  const errors: Errors<ProfileForm> = {};
  const weight = number(form.weight);
  const height = number(form.height);
  const entered = (key: keyof ProfileForm) => form[key].trim() !== "";
  if (entered("weight") && !(weight >= 20 && weight <= 300)) {
    errors.weight = tk("Weight in kg, between 20 and 300.");
  }
  if (entered("height") && !(Number.isInteger(height) && height >= 100 && height <= 250)) {
    errors.height = tk("Height in cm, between 100 and 250.");
  }
  if (entered("birthday") && !isBirthday(form.birthday)) {
    errors.birthday = tk("Enter a date after 1900 that is not in the future.");
  }
  return errors;
}

/** What is saved of a valid form: empty fields are left out, which empties them. */
export function profileInput(form: ProfileForm, gender: Gender | null): UserInput {
  const text = (value: string) => value.trim() || undefined;
  const numeric = (value: string) => (value.trim() === "" ? undefined : Number(value));
  return {
    name: text(form.name),
    weight: numeric(form.weight),
    height: numeric(form.height),
    birthday: text(form.birthday),
    gender: gender ?? undefined,
  };
}

/** Why a minimum can't go with the maximum beside it. */
export const BELOW_MAXIMUM = tk("Must be below the maximum heart rate.");

export type HeartRates = { hrMin: string; hrMax: string };

/**
 * Both heart rates can be empty. The minimum has to be below the maximum, also below `defaultMax`,
 * which takes the place of an empty one.
 */
export function validateHeartRates(rates: HeartRates, defaultMax?: number): Errors<HeartRates> {
  const errors: Errors<HeartRates> = {};
  const isWithin = (value: string, lowest: number, highest: number) => {
    const bpm = number(value);
    return value.trim() === "" || (Number.isInteger(bpm) && bpm >= lowest && bpm <= highest);
  };
  if (!isWithin(rates.hrMin, 40, 150)) {
    errors.hrMin = tk("Minimum heart rate between 40 and 150 bpm.");
  }
  if (!isWithin(rates.hrMax, 120, 230)) {
    errors.hrMax = tk("Maximum heart rate between 120 and 230 bpm.");
  }
  const max = rates.hrMax.trim() === "" ? defaultMax : number(rates.hrMax);
  if (!errors.hrMin && !errors.hrMax && max !== undefined && number(rates.hrMin) >= max) {
    errors.hrMin = BELOW_MAXIMUM;
  }
  return errors;
}

export const validateVo2max = (value: string): string | null =>
  value.trim() === "" || (number(value) > 0 && number(value) <= 100)
    ? null
    : tk("VO2max above 0 and up to 100.");

/** Zone upper bounds must be whole bpm values and strictly ascending. */
export function validateZones(zones: string[]): string | null {
  const values = zones.map(number);
  if (values.some((v) => !Number.isInteger(v) || v < 40 || v > 240)) {
    return tk("Each zone needs a whole number between 40 and 240 bpm.");
  }
  if (values.some((v, i) => i > 0 && v <= values[i - 1])) {
    return tk("Each zone must end above the previous one.");
  }
  return null;
}

/** Bytes → "1.2 GB" style text, "1,2 Go" in French. */
export function formatBytes(bytes: number): string {
  const units = [tk("B"), tk("KB"), tk("MB"), tk("GB"), tk("TB")];
  let value = bytes;
  let unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  const digits = unit === 0 || value >= 100 ? 0 : 1;
  return `${formatNumber(value, digits)} ${t(units[unit])}`;
}
