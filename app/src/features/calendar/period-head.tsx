import { ChevronLeft, ChevronRight, type LucideIcon } from "lucide-react";
import { useState } from "react";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { t, tk } from "@/i18n";
import { cn } from "@/lib/utils";

export function TurnButton({
  icon: Icon,
  label,
  disabled,
  onClick,
}: {
  icon: LucideIcon;
  label: string;
  disabled?: boolean;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      title={label}
      aria-label={label}
      disabled={disabled}
      className="flex size-11 shrink-0 items-center justify-center rounded-xl outline-none enabled:hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50 disabled:opacity-35"
      onClick={onClick}
    >
      <Icon className="size-5" />
    </button>
  );
}

/** The name of the period; a click offers to choose it by a date, or today's. */
export function DateChoice({
  title,
  day,
  today,
  todayLabel = t("Today"),
  onDay,
  onToday,
  className,
}: {
  title: string;
  day: string;
  /** The last day to choose. */
  today: string;
  /** For the button that leads to it. */
  todayLabel?: string;
  onDay: (day: string) => void;
  onToday: () => void;
  className?: string;
}) {
  const [open, setOpen] = useState(false);
  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <button
          type="button"
          title={t("Choose a date")}
          className={cn(
            "min-w-0 truncate rounded-lg px-2 py-1 text-base font-semibold outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50",
            className,
          )}
        >
          {title}
        </button>
      </PopoverTrigger>
      <PopoverContent className="flex w-auto items-center gap-2">
        <Input
          type="date"
          aria-label={t("Date")}
          className="w-auto"
          defaultValue={day}
          max={today}
          onChange={(event) => {
            const { value } = event.target;
            // While a year is typed it has less than four digits, which is no date yet.
            if (parseLocalDay(value)) onDay(value);
          }}
        />
        <Button
          variant="outline"
          onClick={() => {
            onToday();
            setOpen(false);
          }}
        >
          {todayLabel}
        </Button>
      </PopoverContent>
    </Popover>
  );
}

const TURN_LABELS = {
  week: [tk("Previous week"), tk("Next week")],
  month: [tk("Previous month"), tk("Next month")],
  year: [tk("Previous year"), tk("Next year")],
};

/** Turns a year, month or week, with its name between the arrows. */
export function PeriodHead({
  kind,
  hasNext,
  onTurn,
  ...choice
}: {
  kind: keyof typeof TURN_LABELS;
  hasNext: boolean;
  onTurn: (direction: -1 | 1) => void;
  title: string;
  day: string;
  today: string;
  todayLabel?: string;
  onDay: (day: string) => void;
  onToday: () => void;
}) {
  const [previous, next] = TURN_LABELS[kind];
  return (
    <div className="flex items-center justify-between">
      <TurnButton icon={ChevronLeft} label={t(previous)} onClick={() => onTurn(-1)} />
      <DateChoice {...choice} />
      <TurnButton
        icon={ChevronRight}
        label={t(next)}
        disabled={!hasNext}
        onClick={() => onTurn(1)}
      />
    </div>
  );
}
