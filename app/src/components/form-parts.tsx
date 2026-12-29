import { ChevronRight } from "lucide-react";
import { useId, type ReactNode } from "react";

import { Card } from "@/components/ui/card";
import { RadioGroup, RadioGroupItem } from "@/components/ui/radio-group";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { cn } from "@/lib/utils";

/** A part of a form with its title above. */
export function FormSection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section aria-label={title} className="grid min-w-0 gap-2">
      <h3 className="text-[15px] leading-5 font-semibold">{title}</h3>
      {children}
    </section>
  );
}

/** Figures or facts with their names before them, in a card. */
export function FactCard({
  label,
  facts,
}: {
  /** What they are about, for screen readers. */
  label: string;
  facts: { name: string; value: string; isPrivate?: boolean }[];
}) {
  return (
    <Card aria-label={label} role="group" className="gap-0 divide-y rounded-[18px] px-4 py-0.5">
      {facts.map(({ name, value, isPrivate }) => (
        <div key={name} className="flex min-h-[38px] items-center justify-between gap-3 py-1.5">
          <span className="text-muted-foreground">{name}</span>
          <span data-private={isPrivate} className="min-w-0 text-right font-semibold break-words">
            {value}
          </span>
        </div>
      ))}
    </Card>
  );
}

/** Something that is on or off, in a card. */
export function SwitchRow({
  label,
  detail,
  isOn,
  disabled,
  onChange,
}: {
  label: string;
  detail?: string;
  isOn: boolean;
  disabled?: boolean;
  onChange: (isOn: boolean) => void;
}) {
  const id = useId();
  return (
    <div className="flex min-h-[68px] items-center gap-3 py-2">
      <span className="grid flex-1 gap-px">
        <span id={id} className="text-base leading-[21px] font-medium">
          {label}
        </span>
        {detail && (
          <span className="text-[13px] leading-[18px] text-muted-foreground">{detail}</span>
        )}
      </span>
      <button
        type="button"
        role="switch"
        aria-checked={isOn}
        aria-labelledby={id}
        disabled={disabled}
        className={cn(
          "flex h-8 w-13 shrink-0 rounded-full p-[3px] transition-colors outline-none focus-visible:ring-3 focus-visible:ring-ring/50 disabled:opacity-50",
          isOn ? "justify-end bg-primary" : "bg-foreground/20",
        )}
        onClick={() => onChange(!isOn)}
      >
        <span className="size-[26px] rounded-full bg-white" />
      </button>
    </div>
  );
}

type RowOption<T> = { value: T; label: string; detail?: string };

/** One of a few, each with what it means, in a card. */
export function RadioRows<T extends string>({
  label,
  options,
  value,
  onChange,
}: {
  /** What is chosen here, for screen readers. */
  label: string;
  /** With translated labels. */
  options: RowOption<T>[];
  /** `null` while nothing is chosen. */
  value: T | null;
  onChange: (value: T) => void;
}) {
  const id = useId();
  return (
    <RadioGroup
      aria-label={label}
      value={value ?? ""}
      onValueChange={(next) => onChange(next as T)}
      className="gap-0 divide-y"
    >
      {options.map((option) => (
        <label
          key={option.value}
          htmlFor={`${id}-${option.value}`}
          className="flex min-h-14 cursor-pointer items-center gap-3 py-2.5"
        >
          <span className="grid min-w-0 flex-1 gap-px">
            <span className="text-base leading-[21px] font-medium">{option.label}</span>
            {option.detail && (
              <span className="text-[13px] leading-[18px] text-muted-foreground">
                {option.detail}
              </span>
            )}
          </span>
          <RadioGroupItem
            id={`${id}-${option.value}`}
            value={option.value}
            className="size-[22px]"
          />
        </label>
      ))}
    </RadioGroup>
  );
}

/** One of a few in a row of a card, with what is chosen at the right. */
export function SelectRow<T extends string>({
  label,
  detail,
  options,
  value,
  onChange,
}: {
  label: string;
  detail?: string;
  options: RowOption<T>[];
  value: T;
  onChange: (value: T) => void;
}) {
  const id = useId();
  return (
    <div className="flex min-h-14 items-center gap-2.5 py-2">
      <span className="grid min-w-0 flex-1 gap-px">
        <span id={id} className="text-base leading-[21px] font-medium">
          {label}
        </span>
        {detail && (
          <span className="text-[13px] leading-[18px] text-muted-foreground">{detail}</span>
        )}
      </span>
      <Select value={value} onValueChange={(next) => onChange(next as T)}>
        <SelectTrigger
          aria-labelledby={id}
          className="-mr-2 shrink-0 border-transparent bg-transparent text-[15px] font-medium text-primary hover:bg-muted dark:bg-transparent"
        >
          <SelectValue />
        </SelectTrigger>
        <SelectContent align="end">
          {options.map((option) => (
            <SelectItem key={option.value} value={option.value}>
              {option.label}
            </SelectItem>
          ))}
        </SelectContent>
      </Select>
    </div>
  );
}

/** A row of a card that does or opens something, with what it is for below its name. */
export function ActionRow({
  label,
  detail,
  value,
  valueClassName,
  isPrivate,
  disabled,
  className,
  onClick,
}: {
  label: string;
  detail?: string;
  /** At the right, such as what is set now. */
  value?: string;
  valueClassName?: string;
  /** Whether the value is the user's own, which screenshots blur. */
  isPrivate?: boolean;
  disabled?: boolean;
  className?: string;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      disabled={disabled}
      className={cn(
        "flex min-h-14 w-full items-center gap-2.5 py-2 text-left outline-none first:rounded-t-[17px] last:rounded-b-[17px] hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50 disabled:pointer-events-none disabled:opacity-50",
        className,
      )}
      onClick={onClick}
    >
      <span className="grid min-w-0 flex-1 gap-px">
        <span className="text-base leading-[21px] font-medium">{label}</span>
        {detail && (
          <span className="text-[13px] leading-[18px] text-muted-foreground">{detail}</span>
        )}
      </span>
      {value && (
        <span
          data-private={isPrivate}
          className={cn("max-w-[45%] truncate text-muted-foreground", valueClassName)}
        >
          {value}
        </span>
      )}
      <ChevronRight aria-hidden className="size-4 shrink-0 text-muted-foreground" />
    </button>
  );
}
