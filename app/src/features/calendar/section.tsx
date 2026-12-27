import type { ReactNode } from "react";

/** Text that leads to more, beside a heading. */
export function MoreLink({ label, onClick }: { label: string; onClick: () => void }) {
  return (
    <button
      type="button"
      className="shrink-0 rounded-sm text-sm font-medium text-primary outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/50"
      onClick={onClick}
    >
      {label}
    </button>
  );
}

export function SectionHead({ title, children }: { title: string; children?: ReactNode }) {
  return (
    <div className="flex items-baseline justify-between gap-3">
      <h2 className="min-w-0 truncate text-[17px] leading-6 font-semibold">{title}</h2>
      {children}
    </div>
  );
}
