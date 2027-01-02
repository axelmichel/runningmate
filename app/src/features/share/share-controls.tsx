import { Check } from "lucide-react";
import { useId, useState, type ReactNode } from "react";

import { Checkbox } from "@/components/ui/checkbox";
import { Input } from "@/components/ui/input";
import { Slider } from "@/components/ui/slider";
import { t, tk } from "@/i18n";
import { cn } from "@/lib/utils";

import { MAX_SIZE, MIN_SIZE } from "./share-scene";

/** Settings of the same thing, below its name unless that stands above already. */
export function Section({ title, children }: { title?: string; children: ReactNode }) {
  return (
    <section className="grid gap-2.5">
      {title && <h3 className="text-[15px] leading-5 font-semibold">{title}</h3>}
      {children}
    </section>
  );
}

export function Range({
  label,
  value,
  text,
  min,
  max,
  step,
  onChange,
}: {
  label: string;
  value: number;
  /** The value as it is shown. */
  text: string;
  min: number;
  max: number;
  step: number;
  onChange: (value: number) => void;
}) {
  return (
    <div className="grid grid-cols-[6rem_1fr_3rem] items-center gap-2 text-[13px]">
      <span className="text-muted-foreground">{label}</span>
      <Slider
        min={min}
        max={max}
        step={step}
        value={[value]}
        onValueChange={([next]) => onChange(next)}
        aria-label={label}
      />
      <span className="text-right font-semibold tabular-nums">{text}</span>
    </div>
  );
}

export function Tick({
  label,
  isOn,
  isDisabled,
  onChange,
}: {
  label: string;
  isOn: boolean;
  isDisabled?: boolean;
  onChange: (isOn: boolean) => void;
}) {
  return (
    <label className="flex min-h-7 items-center gap-2.5 text-sm">
      <Checkbox
        checked={isOn}
        disabled={isDisabled}
        onCheckedChange={(checked) => onChange(checked === true)}
      />
      {label}
    </label>
  );
}

export function ColorField({
  label,
  value,
  onChange,
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
}) {
  return (
    <label className="flex items-center justify-between gap-3 text-[13px] text-muted-foreground">
      {label}
      <input
        type="color"
        value={value}
        onChange={(event) => onChange(event.target.value)}
        className="h-7 w-12 cursor-pointer rounded border bg-transparent"
      />
    </label>
  );
}

const COLORS = [
  { value: "#ffffff", label: tk("White") },
  { value: "#111111", label: tk("Black") },
  { value: "#701f57", label: tk("Purple") },
  { value: "#f37651", label: tk("Orange") },
  { value: "#ad1759", label: tk("Berry red") },
];

/** Colours that go with the app, and any other one. */
export function ColorChoice({
  value,
  onChange,
}: {
  value: string;
  onChange: (value: string) => void;
}) {
  return (
    <>
      <div role="group" aria-label={t("Colour")} className="flex gap-2">
        {COLORS.map((color) => (
          <button
            key={color.value}
            type="button"
            title={t(color.label)}
            aria-label={t(color.label)}
            aria-pressed={value === color.value}
            className={cn(
              "size-9 rounded-full border outline-none focus-visible:ring-3 focus-visible:ring-ring/50",
              value === color.value && "ring-2 ring-primary ring-offset-2 ring-offset-card",
            )}
            style={{ background: color.value }}
            onClick={() => onChange(color.value)}
          />
        ))}
      </div>
      <ColorField label={t("Other colour")} value={value} onChange={onChange} />
    </>
  );
}

/** A picture or colour to choose, with a tick on the chosen one. */
export function Swatch({
  label,
  isChosen,
  isDisabled,
  className,
  style,
  onClick,
  children,
}: {
  label: string;
  isChosen: boolean;
  isDisabled?: boolean;
  className?: string;
  style?: React.CSSProperties;
  onClick: () => void;
  children?: ReactNode;
}) {
  return (
    <button
      type="button"
      title={label}
      aria-label={label}
      aria-pressed={isChosen}
      disabled={isDisabled}
      className={cn(
        "relative flex size-11 items-center justify-center overflow-hidden rounded-xl border outline-none focus-visible:ring-3 focus-visible:ring-ring/50 disabled:opacity-40",
        isChosen && "ring-2 ring-foreground ring-offset-2 ring-offset-card",
        className,
      )}
      style={style}
      onClick={onClick}
    >
      {children}
      {isChosen && (
        <span className="absolute right-0.5 bottom-0.5 rounded-full bg-black/70 p-0.5 text-white">
          <Check className="size-2.5" />
        </span>
      )}
    </button>
  );
}

/** Pixel size, applied on leaving the field or Enter (clamping while typing would fight it). */
export function SizeInput({
  label,
  value,
  onChange,
}: {
  label: string;
  value: number;
  onChange: (value: number) => void;
}) {
  const id = useId();
  const [draft, setDraft] = useState<string | null>(null);
  const commit = () => {
    const size = Number(draft);
    if (draft !== null && Number.isFinite(size) && size > 0) {
      onChange(Math.round(Math.min(MAX_SIZE, Math.max(MIN_SIZE, size))));
    }
    setDraft(null);
  };
  return (
    <div className="grid gap-1">
      <label htmlFor={id} className="text-[13px] text-muted-foreground">
        {label}
      </label>
      <Input
        id={id}
        type="number"
        min={MIN_SIZE}
        max={MAX_SIZE}
        className="h-10 rounded-[13px]"
        value={draft ?? value}
        onChange={(event) => setDraft(event.target.value)}
        onBlur={commit}
        onKeyDown={(event) => event.key === "Enter" && commit()}
      />
    </div>
  );
}
