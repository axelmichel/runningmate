import type { ReactNode } from "react";

import { cn } from "@/lib/utils";

export type Option<T> = {
  value: T;
  label: string;
  icon?: ReactNode;
  /** Can't be chosen yet: it looks like the others and does nothing. */
  isPlaceholder?: boolean;
};

type ChoiceProps<T> = {
  /** What is chosen here, for screen readers. */
  label: string;
  /** With translated labels. */
  options: Option<T>[];
  /** `null` while none of the options applies. */
  value: T | null;
  onChange: (value: T) => void;
  className?: string;
};

/** Buttons of which one is pressed. */
function Buttons<T extends string | number>({
  label,
  options,
  value,
  onChange,
  className,
  buttonClassName,
  pressedClassName,
}: ChoiceProps<T> & { buttonClassName: string; pressedClassName: string }) {
  return (
    <div role="group" aria-label={label} className={className}>
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          aria-pressed={option.value === value}
          aria-disabled={option.isPlaceholder}
          className={cn(
            "flex h-10 items-center justify-center gap-2 font-medium whitespace-nowrap outline-none focus-visible:ring-3 focus-visible:ring-ring/50",
            buttonClassName,
            option.value === value && pressedClassName,
          )}
          onClick={option.isPlaceholder ? undefined : () => onChange(option.value)}
        >
          {option.icon}
          {option.label}
        </button>
      ))}
    </div>
  );
}

/** Switches between views of the same thing, such as day, week and month. */
export function Switch<T extends string | number>({ className, ...props }: ChoiceProps<T>) {
  return (
    <Buttons
      {...props}
      className={cn(
        "grid w-fit max-w-full auto-cols-[minmax(6.5rem,1fr)] grid-flow-col gap-1 rounded-[16px] bg-muted p-1",
        className,
      )}
      buttonClassName="rounded-[12px] px-3 text-[15px] text-muted-foreground hover:text-foreground"
      pressedClassName="bg-primary font-semibold text-primary-foreground hover:text-primary-foreground"
    />
  );
}

/** Narrows down what is shown, such as to a sport or a period. */
export function Choices<T extends string | number>({ className, ...props }: ChoiceProps<T>) {
  return (
    <Buttons
      {...props}
      className={cn("flex flex-wrap gap-2", className)}
      buttonClassName="rounded-[13px] border bg-card px-3.5 text-sm hover:bg-muted"
      pressedClassName="border-primary bg-primary text-primary-foreground hover:bg-primary/90"
    />
  );
}
