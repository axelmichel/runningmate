import { ChevronLeft, ChevronRight } from "lucide-react";

import { Button } from "@/components/ui/button";
import { t } from "@/i18n";

import { PAGE_SIZE, type usePasses } from "./use-passes";

/** Leads through the pages of `usePasses`, if there are several. */
export function Pager({
  current,
  pageCount,
  total,
  setPage,
}: ReturnType<typeof usePasses>["pager"]) {
  if (pageCount === 1) return null;
  return (
    <div className="flex items-center justify-end gap-2 pt-3 text-sm text-muted-foreground">
      <span className="tabular-nums">
        {t("Page {{page}} / {{pages}} · {{from}}–{{to}} of {{total}}", {
          page: current + 1,
          pages: pageCount,
          from: current * PAGE_SIZE + 1,
          to: Math.min(total, (current + 1) * PAGE_SIZE),
          total,
        })}
      </span>
      <Button
        variant="outline"
        size="icon-sm"
        aria-label={t("Previous page")}
        title={t("Previous page")}
        disabled={current === 0}
        onClick={() => setPage(current - 1)}
      >
        <ChevronLeft />
      </Button>
      <Button
        variant="outline"
        size="icon-sm"
        aria-label={t("Next page")}
        title={t("Next page")}
        disabled={current + 1 >= pageCount}
        onClick={() => setPage(current + 1)}
      >
        <ChevronRight />
      </Button>
    </div>
  );
}
