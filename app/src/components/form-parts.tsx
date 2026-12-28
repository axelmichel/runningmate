import { ChevronRight } from "lucide-react";
import { useId, type ReactNode } from "react";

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

/** Something that is on or off, in a card. */
export function SwitchRow({
  label,
  detail,
  isOn,
  onChange,
}: {
  label: string;
  detail?: string;
  isOn: boolean;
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
        className={cn(
          "flex h-8 w-13 shrink-0 rounded-full p-[3px] transition-colors outline-none focus-visible:ring-3 focus-visible:ring-ring/50",
          isOn ? "justify-end bg-primary" : "bg-foreground/20",
        )}
        onClick={() => onChange(!isOn)}
      >
        <span className="size-[26px] rounded-full bg-white" />
      </button>
    </div>
  );
}

/** A row of a card that does or opens something, with what it is for below its name. */
export function ActionRow({
  label,
  detail,
  value,
  isPrivate,
  disabled,
  onClick,
}: {
  label: string;
  detail?: string;
  /** At the right, such as what is set now. */
  value?: string;
  /** Whether the value is the user's own, which screenshots blur. */
  isPrivate?: boolean;
  disabled?: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      disabled={disabled}
      className="flex min-h-14 w-full items-center gap-2.5 py-2 text-left outline-none first:rounded-t-[17px] last:rounded-b-[17px] hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50 disabled:pointer-events-none disabled:opacity-50"
      onClick={onClick}
    >
      <span className="grid min-w-0 flex-1 gap-px">
        <span className="text-base leading-[21px] font-medium">{label}</span>
        {detail && (
          <span className="text-[13px] leading-[18px] text-muted-foreground">{detail}</span>
        )}
      </span>
      {value && (
        <span data-private={isPrivate} className="max-w-[45%] truncate text-muted-foreground">
          {value}
        </span>
      )}
      <ChevronRight aria-hidden className="size-4 shrink-0 text-muted-foreground" />
    </button>
  );
}
