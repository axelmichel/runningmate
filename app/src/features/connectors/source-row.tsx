import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";

import { Card } from "@/components/ui/card";

/** Where activities come from, how it stands with it, and what can be done with it at the right. */
export function SourceRow({
  icon: Icon,
  name,
  detail,
  title,
  children,
}: {
  icon: LucideIcon;
  name: string;
  detail: string;
  /** More about the detail on hovering it, such as the whole path. */
  title?: string;
  children: ReactNode;
}) {
  return (
    <Card className="flex-row items-center gap-3 rounded-[18px] px-3 py-2.5">
      <span className="flex size-11 shrink-0 items-center justify-center rounded-[13px] bg-muted">
        <Icon className="size-[22px]" />
      </span>
      <span className="grid min-w-0 flex-1 gap-0.5">
        <span className="text-base leading-5 font-semibold">{name}</span>
        <span
          data-private
          title={title}
          className="text-[13px] leading-[17px] break-words text-muted-foreground"
        >
          {detail}
        </span>
      </span>
      {children}
    </Card>
  );
}
