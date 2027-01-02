import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { position, segmentOf, type Scale } from "./scales";

/** A scale in coloured segments, each named below it, with a mark at `value`. */
export function ScaleBar({ scale, value }: { scale: Scale; value: number }) {
  const current = segmentOf(scale, value);
  return (
    <div className="relative pt-1">
      <div className="flex gap-[3px]">
        {scale.segments.map((segment) => (
          <div key={segment.label} className="min-w-0 flex-1 text-center">
            <div className="h-3 rounded-sm" style={{ backgroundColor: segment.color }} />
            <div
              className={cn(
                "mt-1.5 text-[13px] leading-[17px] break-words hyphens-auto",
                segment === current ? "font-semibold" : "text-muted-foreground",
              )}
            >
              {t(segment.label)}
            </div>
          </div>
        ))}
      </div>
      <div
        aria-hidden
        className="absolute top-0 -ml-2.5 size-5 rounded-full border-4 border-card bg-foreground ring-1 ring-border"
        style={{ left: `${position(scale, value)}%` }}
      />
    </div>
  );
}
