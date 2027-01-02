import type { ReactNode } from "react";

import { Card } from "@/components/ui/card";
import { SectionHead } from "@/features/calendar/section";
import { cn } from "@/lib/utils";

/** A part of an activity: its title with a note or a button beside it, and what it tells. */
export function SectionCard({
  title,
  aside,
  className,
  children,
}: {
  title: string;
  aside?: ReactNode;
  className?: string;
  children: ReactNode;
}) {
  return (
    <Card className={cn("gap-3 rounded-[18px] px-4 pt-3.5 pb-4", className)}>
      <SectionHead title={title}>
        {typeof aside === "string" ? (
          <span className="shrink-0 text-[13px] text-muted-foreground tabular-nums">{aside}</span>
        ) : (
          aside
        )}
      </SectionHead>
      {children}
    </Card>
  );
}
