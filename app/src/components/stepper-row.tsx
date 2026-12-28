import { useState } from "react";

import { Card } from "@/components/ui/card";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import type { StepperFormat } from "./stepper-format";

const BUTTON =
  "flex size-11 shrink-0 items-center justify-center rounded-[12px] bg-muted text-xl leading-none outline-none hover:bg-muted/70 focus-visible:ring-3 focus-visible:ring-ring/50 disabled:pointer-events-none disabled:opacity-40";

/**
 * A value that is typed, or changed with a button at each side, as `StepperRow` of the iPhone app.
 * `null` is no value.
 */
export function StepperRow({
  name,
  detail,
  value,
  step,
  first,
  least,
  most = Infinity,
  unit,
  empty = "–",
  format,
  isInCard,
  autoFocus,
  onChange,
}: {
  name: string;
  detail?: string;
  value: number | null;
  /** How much a click on a button adds or takes away. */
  step: number;
  /** Where the button for more begins without a value, instead of a `step`. */
  first?: number;
  /** Down there the button for less is off. Without it, it goes on to no value. */
  least?: number;
  /** From there on the button for more is off. */
  most?: number;
  unit?: string;
  /** Instead of a value. */
  empty?: string;
  format: StepperFormat;
  /** Whether it stands in a card with others, and does not make its own. */
  isInCard?: boolean;
  /** Whether it is typed in at once. */
  autoFocus?: boolean;
  /** Nothing above zero is no value. */
  onChange: (value: number | null) => void;
}) {
  // What is being typed; `null` while the field isn't being used.
  const [typed, setTyped] = useState<string | null>(null);
  const change = (next: number | null) => onChange(next !== null && next > 0 ? next : null);
  const stepBy = (by: number) => {
    setTyped(null);
    change(value === null ? (first ?? by) : value + by);
  };
  const text = typed ?? (value === null ? "" : format.shown(value));
  const row = (
    <div className={cn("flex min-h-15 items-center gap-2", isInCard && "py-2")}>
      <span className="grid min-w-0 flex-1">
        <span className="text-base leading-[21px] font-medium">{name}</span>
        {detail && (
          <span className="text-[13px] leading-[18px] text-muted-foreground">{detail}</span>
        )}
      </span>
      <button
        type="button"
        aria-label={t("Decrease: {{name}}", { name })}
        className={BUTTON}
        disabled={value === null || (least !== undefined && value <= least)}
        onClick={() => stepBy(-step)}
      >
        −
      </button>
      <span className="flex max-w-[110px] min-w-[78px] items-baseline justify-center gap-1 text-[17px] font-semibold tabular-nums">
        <input
          autoFocus={autoFocus}
          aria-label={name}
          value={text}
          placeholder={empty}
          size={Math.max(1, (text || empty).length)}
          className="min-w-0 rounded-sm bg-transparent text-center outline-none [field-sizing:content] placeholder:text-foreground focus-visible:ring-3 focus-visible:ring-ring/50"
          onFocus={() => setTyped(value === null ? "" : format.typed(value))}
          onBlur={() => setTyped(null)}
          onChange={({ target }) => {
            if (!format.allowed.test(target.value)) return;
            setTyped(target.value);
            change(format.parse(target.value));
          }}
        />
        {unit && value !== null && <span className="text-[13px] font-medium">{unit}</span>}
      </span>
      <button
        type="button"
        aria-label={t("Increase: {{name}}", { name })}
        className={BUTTON}
        disabled={(value ?? 0) >= most}
        onClick={() => stepBy(step)}
      >
        +
      </button>
    </div>
  );
  return isInCard ? row : <Card className="rounded-[18px] py-0 pr-3.5 pl-4">{row}</Card>;
}
