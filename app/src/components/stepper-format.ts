import { clock } from "@/features/calendar/period-texts";
import { formatNumber } from "@/lib/format";

/** How a value of a `StepperRow` is written and typed, as `StepperFormat` of the iPhone app. */
export type StepperFormat = {
  shown: (value: number) => string;
  typed: (value: number) => string;
  /** `null` for what is no value. */
  parse: (text: string) => number | null;
  /** What can stand in the field while typing. */
  allowed: RegExp;
};

/** A number with up to `decimals`, with a comma or a point. */
export function numberFormat(decimals = 0): StepperFormat {
  const plain = (value: number) => String(Number(value.toFixed(decimals)));
  const sign = () => formatNumber(0.5, 1).replace(/\d/g, "");
  return {
    shown: (value) => formatNumber(value, plain(value).split(".")[1]?.length ?? 0),
    typed: (value) => plain(value).replace(".", sign()),
    parse: (text) => (/\d/.test(text) ? Number(text.replace(",", ".")) : null),
    allowed: decimals === 0 ? /^\d{0,7}$/ : new RegExp(`^\\d{0,6}([.,]\\d{0,${decimals}})?$`),
  };
}

/** A time in seconds: "45" are minutes, "50:00" minutes and seconds, "1:45:00" with hours. */
export const TIME_FORMAT: StepperFormat = {
  shown: clock,
  typed: clock,
  parse: (text) => {
    const [a, b, c] = text.split(":").map((part) => Number(part) || 0);
    if (c !== undefined) return a * 3600 + b * 60 + c;
    return a * 60 + (b ?? 0);
  },
  allowed: /^\d{0,3}(:\d{0,2}){0,2}$/,
};
