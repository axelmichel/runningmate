import { useState } from "react";

import type { User } from "@/bindings/User";
import type { ZonesPreview } from "@/bindings/ZonesPreview";
import { ActionRow } from "@/components/form-parts";
import { Card } from "@/components/ui/card";
import { SectionHead } from "@/features/calendar/section";
import { useToday } from "@/features/dashboard/use-today";
import { t, tk } from "@/i18n";

import { DetailDialog } from "./detail-dialog";
import { detailRow, type DetailKey } from "./details";
import type { Details } from "./use-user";

const GROUPS: { title: string; keys: DetailKey[] }[] = [
  { title: tk("About you"), keys: ["birthday", "gender", "weight"] },
  { title: tk("Heart rate"), keys: ["hrMax", "hrMin"] },
  // The iPhone app doesn't have these.
  { title: tk("Only on the Mac"), keys: ["name", "height", "vo2max"] },
];

/** The details of the user, each opening a dialog to change it. */
export function DetailsSection({
  user,
  preview,
  onSave,
}: {
  user: User | null;
  preview: ZonesPreview | undefined;
  onSave: (change: Partial<Details>) => void;
}) {
  const today = useToday();
  const [editing, setEditing] = useState<DetailKey | null>(null);
  return (
    <>
      {GROUPS.map(({ title, keys }) => (
        <section key={title} aria-label={t(title)} className="grid gap-3.5">
          <SectionHead title={t(title)} />
          <Card className="gap-0 divide-y rounded-[18px] py-0 [&>button]:px-4">
            {keys.map((key) => {
              const { value, ...row } = detailRow(key, user, preview, today);
              return (
                <ActionRow
                  key={key}
                  {...row}
                  value={value ?? t("Enter")}
                  valueClassName={value === null ? "font-medium text-primary" : "text-foreground"}
                  isPrivate={value !== null}
                  onClick={() => setEditing(key)}
                />
              );
            })}
          </Card>
        </section>
      ))}
      {editing && (
        <DetailDialog
          detail={editing}
          user={user}
          preview={preview}
          onClose={() => setEditing(null)}
          onSave={onSave}
        />
      )}
    </>
  );
}
