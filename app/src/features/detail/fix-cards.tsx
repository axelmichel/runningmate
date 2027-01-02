import { TriangleAlert, X } from "lucide-react";
import type { ReactNode } from "react";

import { Button } from "@/components/ui/button";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { SectionCard } from "./section-card";

const NOTE = "text-[13px] leading-[19px] text-muted-foreground tabular-nums";

/** What seems wrong with the recording; choosing something selects its stretch. */
export function ProblemsCard({
  problems,
  none,
}: {
  problems: { label: string; detail: string; isSelected: boolean; onSelect: () => void }[];
  /** Said when there are none. */
  none: string;
}) {
  return (
    <SectionCard title={t("Problems found")}>
      {problems.length === 0 && <p className={NOTE}>{none}</p>}
      {problems.map(({ label, detail, isSelected, onSelect }, i) => (
        <button
          key={i}
          type="button"
          aria-pressed={isSelected}
          className={cn(
            "flex w-full items-center gap-3 rounded-[13px] border px-3 py-2 text-left outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50",
            isSelected && "border-primary",
          )}
          onClick={onSelect}
        >
          <TriangleAlert className="size-[18px] shrink-0 text-(--problem)" />
          <span className="min-w-0 text-[15px] leading-[22px] font-semibold">
            {label}
            <span className={cn(NOTE, "block font-normal")}>{detail}</span>
          </span>
        </button>
      ))}
    </SectionCard>
  );
}

function Figure({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <dt className={NOTE}>{label}</dt>
      <dd className="text-[17px] leading-6 font-semibold tabular-nums">{value}</dd>
    </div>
  );
}

/** What is changed so far, what comes of it, and saving it. */
export function FixesCard({
  fixes,
  onRemove,
  recorded,
  after,
  isSaving,
  onSave,
  children,
}: {
  fixes: { label: string; detail: string }[];
  onRemove: (index: number) => void;
  /** The whole activity before and after the fixes. */
  recorded: string;
  after: string;
  isSaving: boolean;
  onSave: () => void;
  /** Below Save, such as resetting to the original. */
  children?: ReactNode;
}) {
  return (
    <SectionCard title={t("Fixes")}>
      {fixes.length === 0 ? (
        <p className={NOTE}>{t("No fixes yet.")}</p>
      ) : (
        <ul className="divide-y border-y">
          {fixes.map(({ label, detail }, i) => (
            <li key={i} className="flex items-center justify-between gap-2 py-2 text-sm">
              <span className="min-w-0 font-medium">
                {label}
                <span className={cn(NOTE, "block font-normal")}>{detail}</span>
              </span>
              <Button
                size="icon"
                variant="ghost"
                aria-label={t("Remove")}
                title={t("Remove")}
                onClick={() => onRemove(i)}
              >
                <X />
              </Button>
            </li>
          ))}
        </ul>
      )}
      <dl className="grid grid-cols-2 gap-3">
        <Figure label={t("Recorded")} value={recorded} />
        <Figure label={t("After the fixes")} value={after} />
      </dl>
      <Button size="xl" onClick={onSave} disabled={fixes.length === 0 || isSaving}>
        {isSaving ? t("Saving…") : t("Save and recompute")}
      </Button>
      {children}
    </SectionCard>
  );
}
