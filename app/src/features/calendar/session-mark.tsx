import { ArrowDown, ArrowUp, Check, ChevronsRight, Minus, X, type LucideIcon } from "lucide-react";
import type { CSSProperties } from "react";

import type { Verdict } from "@/bindings/Verdict";
import { KIND_LABELS, checkText } from "@/features/training/training-math";
import { useActivitySession } from "@/features/training/use-training";
import { t, withLabel } from "@/i18n";
import { cn } from "@/lib/utils";

import type { DayMark } from "./period";

type Rated = Exclude<Verdict, "planned">;

/** The signs of the iPhone. */
const SIGNS: Record<Rated, { icon: LucideIcon; color: string }> = {
  done: { icon: Check, color: "var(--verdict-done)" },
  partial: { icon: Minus, color: "var(--verdict-partial)" },
  tooHard: { icon: ArrowUp, color: "var(--verdict-harder)" },
  tooEasy: { icon: ArrowDown, color: "var(--verdict-easier)" },
  missed: { icon: X, color: "var(--verdict-none)" },
  skipped: { icon: ChevronsRight, color: "var(--verdict-none)" },
};

/** How a session went as a sign in a circle, or an empty dashed one while it is ahead. */
export function SessionMark({
  verdict,
  size,
  className,
}: {
  verdict: Verdict;
  /** Pixels. */
  size: number;
  className?: string;
}) {
  const style: CSSProperties = { width: size, height: size };
  if (verdict === "planned") {
    return (
      <span
        aria-hidden
        className={cn(
          "inline-block shrink-0 rounded-full border-dashed border-primary",
          size < 20 ? "border" : "border-2",
          className,
        )}
        style={style}
      />
    );
  }
  const { icon: Sign, color } = SIGNS[verdict];
  return (
    <span
      aria-hidden
      className={cn(
        "inline-flex shrink-0 items-center justify-center rounded-full text-(--on-verdict)",
        className,
      )}
      style={{ ...style, background: color }}
    >
      <Sign style={{ width: size * 0.63, height: size * 0.63 }} strokeWidth={4} />
    </span>
  );
}

/** The badge at the corner of a day. */
export function DayBadge({ mark, hasRing }: { mark: DayMark; hasRing: boolean }) {
  const verdict = mark.verdict ?? (mark.isPlanned && !hasRing ? "planned" : null);
  if (!verdict) return null;
  return (
    <span className="absolute right-0 bottom-0 flex translate-x-1/4 translate-y-1/4 rounded-full border-2 border-card bg-card">
      <SessionMark verdict={verdict} size={13} />
    </span>
  );
}

/** What the signs of the days mean. */
export function MarkLegend() {
  return (
    <div className="flex flex-wrap justify-center gap-x-4 gap-y-1 text-xs text-muted-foreground">
      <span className="flex items-center gap-1.5">
        <SessionMark verdict="planned" size={13} />
        {t("Training planned")}
      </span>
      <span className="flex items-center gap-1.5">
        <SessionMark verdict="done" size={13} />
        {t("Training rated")}
      </span>
    </div>
  );
}

/** How the session went that an activity did. */
export function ActivitySessionMark({
  activityId,
  enabled,
}: {
  activityId: number;
  enabled: boolean;
}) {
  const { data: found } = useActivitySession(activityId, enabled);
  if (!found) return null;
  const { session, check } = found.status;
  const label = withLabel(
    found.planName,
    `${t(KIND_LABELS[session.kind])} · ${checkText(found.status)}`,
  );
  return (
    <span role="img" title={label} aria-label={label} className="flex">
      <SessionMark verdict={check.verdict} size={18} />
    </span>
  );
}
