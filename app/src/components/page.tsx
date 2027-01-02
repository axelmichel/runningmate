import type { LucideIcon } from "lucide-react";
import type { ComponentProps, ReactNode } from "react";

import { useColumns } from "@/hooks/use-frame";
import { cn } from "@/lib/utils";

/** Head of a page: title, what it stands for and buttons on the right. The window is moved by it. */
export function PageHeader({
  title,
  subtitle,
  leading,
  isPrivate,
  children,
}: {
  title: string;
  subtitle?: string;
  /** Before the title, such as the way back. */
  leading?: ReactNode;
  /** Whether title and subtitle are the user's own, which screenshots blur. */
  isPrivate?: boolean;
  children?: ReactNode;
}) {
  return (
    <header
      data-tauri-drag-region
      className="flex shrink-0 items-center gap-3.5 px-7 pt-[26px] pb-[18px] select-none"
    >
      {leading}
      <div data-tauri-drag-region className="min-h-14 min-w-0 flex-1">
        <h1
          data-tauri-drag-region
          data-private={isPrivate}
          className="truncate text-[28px] leading-[34px] font-semibold tracking-[-0.02em]"
        >
          {title}
        </h1>
        {subtitle && (
          <p
            data-tauri-drag-region
            data-private={isPrivate}
            className="mt-px truncate text-[13px] leading-[18px] text-muted-foreground"
          >
            {subtitle}
          </p>
        )}
      </div>
      {children}
    </header>
  );
}

/** Square button at the right of the head. */
export function PageAction({
  label,
  icon: Icon,
  className,
  ...props
}: Omit<ComponentProps<"button">, "children"> & { label: string; icon: LucideIcon }) {
  return (
    <button
      type="button"
      title={label}
      aria-label={label}
      className={cn(
        "flex size-11 shrink-0 items-center justify-center rounded-xl border bg-card text-primary outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50 disabled:pointer-events-none disabled:opacity-40 aria-pressed:bg-muted",
        className,
      )}
      {...props}
    >
      <Icon className="size-5" />
    </button>
  );
}

/**
 * Scrolling content of a page, with the margins of the frame. It is as wide as the frame
 * (`100cqw`) and not as what a scrollbar leaves of it, so that it ends where the head does; the
 * scrollbar lies in its margin.
 */
export function PageBody({ className, ...props }: ComponentProps<"div">) {
  return (
    <div className="@container h-full">
      <div className="h-full overflow-x-hidden overflow-y-auto">
        <div className={cn("grid w-[100cqw] gap-[18px] px-7 pt-px pb-8", className)} {...props} />
      </div>
    </div>
  );
}

const COLUMN = "grid min-w-0 content-start gap-3.5";

/**
 * Period, content and further information beside each other. With room for two columns only, the
 * third goes under the first, or under the second (`thirdUnder`).
 */
export function PageColumns({
  first,
  second,
  third,
  thirdUnder = "first",
}: {
  first: ReactNode;
  second: ReactNode;
  third: ReactNode;
  thirdUnder?: "first" | "second";
}) {
  const three = useColumns() === 3;
  const under = (column: "first" | "second") => !three && thirdUnder === column;
  return (
    <div
      data-columns={three ? 3 : 2}
      className={cn(
        "grid gap-x-6",
        three
          ? "grid-cols-[358px_minmax(0,1fr)_358px]"
          : // The first row is as tall as what the third column goes under.
            "grid-cols-[358px_minmax(0,1fr)] grid-rows-[auto_1fr] gap-y-3.5",
      )}
    >
      <div className={cn(COLUMN, under("second") && "row-span-2")}>{first}</div>
      <div className={cn(COLUMN, under("first") && "row-span-2")}>{second}</div>
      <div className={cn(COLUMN, under("second") && "col-start-2")}>{third}</div>
    </div>
  );
}

/** Wide content with further information beside it; the content takes the place of two columns. */
export function WideColumns({ wide, side }: { wide: ReactNode; side: ReactNode }) {
  return (
    <div
      data-columns={useColumns()}
      className="grid grid-cols-[minmax(0,1fr)_358px] items-start gap-x-6"
    >
      <div className={COLUMN}>{wide}</div>
      <div className={COLUMN}>{side}</div>
    </div>
  );
}

/** Cards of the same kind, as many beside each other as there are columns. */
export function CardGrid({ className, ...props }: ComponentProps<"div">) {
  const columns = useColumns();
  return (
    <div
      data-columns={columns}
      className={cn(
        "grid gap-3.5",
        columns === 3
          ? "grid-cols-[repeat(3,minmax(0,1fr))]"
          : "grid-cols-[repeat(2,minmax(0,1fr))]",
        className,
      )}
      {...props}
    />
  );
}
