import {
  ArrowDown,
  ArrowUp,
  ChevronLeft,
  ChevronRight,
  Columns3,
  Ellipsis,
  Eye,
  RotateCcw,
  Trash2,
  Upload,
} from "lucide-react";
import { useState, type CSSProperties } from "react";

import type { ActivityPage } from "@/bindings/ActivityPage";
import type { ActivityRow } from "@/bindings/ActivityRow";
import type { SortDirection } from "@/bindings/SortDirection";
import type { SortField } from "@/bindings/SortField";
import type { ViewMode } from "@/bindings/ViewMode";
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/components/ui/alert-dialog";
import { Button } from "@/components/ui/button";
import {
  DropdownMenu,
  DropdownMenuCheckboxItem,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { OPTIONAL_COLUMNS, columnsFor, type Column, type OptionalColumn } from "./columns";

export type Sort = { field: SortField; direction: SortDirection };

const COLUMNS_STORAGE_KEY = "runningmate-table-columns";

/** Optional columns switched on, kept in localStorage. */
function useOptionalColumns() {
  const [shown, setShown] = useState<OptionalColumn[]>(() => {
    try {
      const stored: unknown = JSON.parse(localStorage.getItem(COLUMNS_STORAGE_KEY) ?? "[]");
      return OPTIONAL_COLUMNS.map((c) => c.key).filter(
        (key) => Array.isArray(stored) && stored.includes(key),
      );
    } catch {
      return [];
    }
  });
  const toggle = (key: OptionalColumn, on: boolean) =>
    setShown((current) => {
      const next = on ? [...current, key] : current.filter((k) => k !== key);
      localStorage.setItem(COLUMNS_STORAGE_KEY, JSON.stringify(next));
      return next;
    });
  return [shown, toggle] as const;
}

/** The column up to which they are pinned on the left while the table scrolls sideways. */
const LAST_PINNED = "title";

/** Opaque backgrounds for pinned cells, matching the row's hover and selected states. */
const PINNED_CELL =
  "sticky z-[1] bg-card group-hover/row:bg-[color-mix(in_oklab,var(--color-muted)_50%,var(--color-card))] group-data-[state=selected]/row:bg-muted";
const PINNED_HEAD = "sticky z-[2] bg-card";

type Pin = { left: number; width: number; last: boolean };

/** Left offsets of the pinned data columns. */
function pinsFor(columns: Column[]): (Pin | undefined)[] {
  const lastPinned = columns.findIndex(({ sortField }) => sortField === LAST_PINNED);
  const pins: (Pin | undefined)[] = [];
  let left = 0;
  columns.forEach(({ width }, index) => {
    if (index > lastPinned || width === undefined) {
      pins.push(undefined);
      return;
    }
    pins.push({ left, width, last: index === lastPinned });
    left += width;
  });
  return pins;
}

function pinStyle(pin: Pin | undefined): CSSProperties | undefined {
  return pin && { left: pin.left, width: pin.width, minWidth: pin.width, maxWidth: pin.width };
}

type ActivityTableProps = {
  view: ViewMode;
  /** The local day, "YYYY-MM-DD". */
  today: string;
  page: ActivityPage | undefined;
  pageIndex: number;
  pageSize: number;
  onPageChange: (pageIndex: number) => void;
  sort: Sort;
  onSortChange: (sort: Sort) => void;
  /** Activity shown in the side panel. */
  activeId: number | null;
  onActivate: (id: number) => void;
  onDelete: (row: ActivityRow) => void;
  /** Recompute from the archived TCX file. */
  onReimport: (row: ActivityRow) => void;
  onOpenDetails: (row: ActivityRow) => void;
  onUploadGarmin: (row: ActivityRow) => void;
};

export function ActivityTable({
  view,
  today,
  page,
  pageIndex,
  pageSize,
  onPageChange,
  sort,
  onSortChange,
  activeId,
  onActivate,
  onDelete,
  onReimport,
  onOpenDetails,
  onUploadGarmin,
}: ActivityTableProps) {
  const [pendingDelete, setPendingDelete] = useState<ActivityRow | null>(null);
  const [optionalColumns, toggleColumn] = useOptionalColumns();
  const columns = columnsFor(view, optionalColumns);
  // One entry per data column.
  const pins = pinsFor(columns);
  // All sports have few columns, which fit without scrolling.
  const scrolls = view !== "All" || optionalColumns.length > 0;
  const pinClass = (pin: Pin | undefined, base: string) =>
    pin && cn(base, scrolls && pin.last && "shadow-[inset_-1px_0_0_var(--color-border)]");
  const rows = page?.rows ?? [];
  const total = page?.total ?? 0;
  const pageCount = Math.max(1, Math.ceil(total / pageSize));

  const toggleSort = (field: SortField) =>
    onSortChange(
      sort.field === field
        ? { field, direction: sort.direction === "asc" ? "desc" : "asc" }
        : {
            field,
            direction: ["title", "location", "type"].includes(field) ? "asc" : "desc",
          },
    );

  return (
    <div className="flex min-h-0 min-w-0 flex-1 flex-col">
      <div className="flex max-h-full min-h-0 flex-col overflow-hidden rounded-[18px] border bg-card">
        {/* The table container is the only scroll area, so the header and the pinned columns
            stay in place in both directions. */}
        <Table containerClassName="scrollbar-visible min-h-0 flex-1 overflow-auto">
          <TableHeader className="sticky top-0 z-10 bg-card">
            <TableRow>
              {columns.map((column, index) => (
                <TableHead
                  key={column.sortField}
                  style={pinStyle(pins[index])}
                  className={cn(
                    "text-[13px] font-normal text-muted-foreground first:pl-3",
                    column.align === "right" && "text-right",
                    pinClass(pins[index], PINNED_HEAD),
                  )}
                  aria-sort={
                    sort.field === column.sortField
                      ? sort.direction === "asc"
                        ? "ascending"
                        : "descending"
                      : undefined
                  }
                >
                  <button
                    type="button"
                    className={cn(
                      "inline-flex items-center gap-1 hover:text-foreground",
                      sort.field === column.sortField && "text-foreground",
                    )}
                    onClick={() => toggleSort(column.sortField)}
                  >
                    {t(column.header)}
                    {sort.field === column.sortField &&
                      (sort.direction === "asc" ? (
                        <ArrowUp className="size-3" />
                      ) : (
                        <ArrowDown className="size-3" />
                      ))}
                  </button>
                </TableHead>
              ))}
              <TableHead className="w-10">
                <DropdownMenu>
                  <DropdownMenuTrigger asChild>
                    <Button
                      variant="ghost"
                      size="icon-sm"
                      aria-label={t("Columns")}
                      title={t("Columns")}
                    >
                      <Columns3 />
                    </Button>
                  </DropdownMenuTrigger>
                  <DropdownMenuContent align="end">
                    <DropdownMenuLabel>{t("Columns")}</DropdownMenuLabel>
                    {OPTIONAL_COLUMNS.map(({ key, label }) => (
                      <DropdownMenuCheckboxItem
                        key={key}
                        checked={optionalColumns.includes(key)}
                        onCheckedChange={(checked) => toggleColumn(key, checked === true)}
                      >
                        {t(label)}
                      </DropdownMenuCheckboxItem>
                    ))}
                  </DropdownMenuContent>
                </DropdownMenu>
              </TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {rows.map((row) => (
              <TableRow
                key={row.id}
                data-state={row.id === activeId ? "selected" : undefined}
                className="group/row cursor-pointer"
                onClick={() => onActivate(row.id)}
                onDoubleClick={() => onOpenDetails(row)}
              >
                {columns.map((column, index) => (
                  <TableCell
                    key={column.sortField}
                    style={pinStyle(pins[index])}
                    className={cn(
                      "first:pl-3",
                      column.align === "right" && "text-right tabular-nums",
                      pinClass(pins[index], PINNED_CELL),
                    )}
                  >
                    {column.render(row, today, () => onOpenDetails(row))}
                  </TableCell>
                ))}
                <TableCell onClick={(event) => event.stopPropagation()}>
                  <DropdownMenu>
                    <DropdownMenuTrigger asChild>
                      <Button
                        variant="ghost"
                        size="icon-sm"
                        aria-label={t("Activity actions")}
                        className="text-muted-foreground"
                      >
                        <Ellipsis />
                      </Button>
                    </DropdownMenuTrigger>
                    <DropdownMenuContent align="end">
                      <DropdownMenuItem onSelect={() => onOpenDetails(row)}>
                        <Eye />
                        {t("View details")}
                      </DropdownMenuItem>
                      <DropdownMenuItem onSelect={() => onReimport(row)}>
                        <RotateCcw />
                        {t("Re-import from TCX")}
                      </DropdownMenuItem>
                      <DropdownMenuItem onSelect={() => onUploadGarmin(row)}>
                        <Upload />
                        {t("Upload to Garmin Connect")}
                      </DropdownMenuItem>
                      <DropdownMenuSeparator />
                      <DropdownMenuItem
                        variant="destructive"
                        onSelect={() => setPendingDelete(row)}
                      >
                        <Trash2 />
                        {t("Delete…")}
                      </DropdownMenuItem>
                    </DropdownMenuContent>
                  </DropdownMenu>
                </TableCell>
              </TableRow>
            ))}
            {page && rows.length === 0 && (
              <TableRow>
                <TableCell
                  colSpan={columns.length + 1}
                  className="py-10 text-center text-muted-foreground"
                >
                  {t("No activities match.")}
                </TableCell>
              </TableRow>
            )}
          </TableBody>
        </Table>
        <div className="flex min-h-12 shrink-0 items-center justify-between gap-4 border-t px-4 text-[13px] text-muted-foreground tabular-nums">
          <span>
            {t("{{from}}–{{to}} of {{total}}", {
              from: formatNumber(total === 0 ? 0 : pageIndex * pageSize + 1),
              to: formatNumber(Math.min(total, (pageIndex + 1) * pageSize)),
              total: formatNumber(total),
            })}
          </span>
          <div className="flex items-center gap-2">
            {t("Page {{page}} of {{pages}}", { page: pageIndex + 1, pages: pageCount })}
            {pageCount > 1 && (
              <>
                <Button
                  variant="outline"
                  size="icon-sm"
                  aria-label={t("Previous page")}
                  disabled={pageIndex === 0}
                  onClick={() => onPageChange(pageIndex - 1)}
                >
                  <ChevronLeft />
                </Button>
                <Button
                  variant="outline"
                  size="icon-sm"
                  aria-label={t("Next page")}
                  disabled={pageIndex + 1 >= pageCount}
                  onClick={() => onPageChange(pageIndex + 1)}
                >
                  <ChevronRight />
                </Button>
              </>
            )}
          </div>
        </div>
      </div>

      <AlertDialog
        open={pendingDelete !== null}
        onOpenChange={(open) => !open && setPendingDelete(null)}
      >
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t("Delete activity?")}</AlertDialogTitle>
            <AlertDialogDescription>
              {t(
                "“{{title}}” is removed with everything that belongs to it: its file, splits, weather, best performances, segment passes and summary, and the photos and videos copied into RunningMate. Linked originals stay where they are. This can't be undone.",
                { title: pendingDelete?.title },
              )}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>{t("Cancel")}</AlertDialogCancel>
            <AlertDialogAction
              variant="destructive"
              onClick={() => pendingDelete && onDelete(pendingDelete)}
            >
              {t("Delete")}
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  );
}
