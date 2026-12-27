import { Card } from "@/components/ui/card";
import { cn } from "@/lib/utils";

/** A figure with its name above and a note below; with `onClick` it leads to more. */
export function StatCard({
  label,
  value,
  hint,
  onClick,
}: {
  label: string;
  value: string;
  hint?: string;
  onClick?: () => void;
}) {
  const content = (
    <>
      <div className="text-[13px] leading-[18px] text-muted-foreground">{label}</div>
      <div className="text-[22px] leading-7 font-semibold tracking-[-0.01em] tabular-nums">
        {value}
      </div>
      {hint && <div className="text-xs text-muted-foreground">{hint}</div>}
    </>
  );
  const inner = "h-full rounded-[inherit] px-3.5 py-3 text-left";
  return (
    <Card size="sm" className="rounded-[16px] p-0">
      {onClick ? (
        <button
          type="button"
          className={cn(
            inner,
            "transition-colors outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50",
          )}
          onClick={onClick}
        >
          {content}
        </button>
      ) : (
        <div className={inner}>{content}</div>
      )}
    </Card>
  );
}
