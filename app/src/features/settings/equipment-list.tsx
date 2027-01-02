import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import type { Equipment } from "@/bindings/Equipment";
import type { EquipmentKind } from "@/bindings/EquipmentKind";
import { ActionRow } from "@/components/form-parts";
import { Card } from "@/components/ui/card";
import { MoreLink, SectionHead } from "@/features/calendar/section";
import { LoadError } from "@/features/daily-values/parts";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { EquipmentDialog } from "./equipment-dialog";
import type { EquipmentInput } from "./equipment-input";

/** Shoes or bikes with their distance; each opens a dialog to change or delete it. */
export function EquipmentList({ kind }: { kind: EquipmentKind }) {
  const queryClient = useQueryClient();
  const [editing, setEditing] = useState<Equipment | "new" | null>(null);
  const { data: items, error } = useQuery({
    queryKey: ["equipment", kind],
    queryFn: () => api.listEquipment(kind),
  });
  // Every equipment command returns the updated list.
  const handlers = {
    onSuccess: (list: Equipment[]) => queryClient.setQueryData(["equipment", kind], list),
    onError: (e: unknown) => toast.error(t("Could not save: {{error}}", { error: String(e) })),
  };
  const save = useMutation({
    mutationFn: ({ id, name, weight, inUse }: EquipmentInput & { id?: number }) =>
      id === undefined
        ? api.addEquipment(kind, name, weight, inUse)
        : api.updateEquipment(kind, id, name, weight, inUse),
    ...handlers,
  });
  const remove = useMutation({
    mutationFn: (id: number) => api.deleteEquipment(kind, id),
    ...handlers,
    onError: (e: unknown) => toast.error(t("Could not delete: {{error}}", { error: String(e) })),
  });
  const isBike = kind === "bike";
  const title = isBike ? t("Bikes") : t("Shoes");

  return (
    <section aria-label={title} className="grid gap-3.5">
      <SectionHead title={title}>
        <MoreLink label={t("Add")} onClick={() => setEditing("new")} />
      </SectionHead>
      {!items ? (
        <LoadError error={error} />
      ) : (
        <Card className="gap-0 divide-y rounded-[18px] py-0 [&>button]:px-4">
          {items.map((item) => (
            <ActionRow
              key={item.id}
              label={item.name}
              detail={[
                item.inUse ? t("In use") : t("No longer in use"),
                ...(item.weight ? [`${formatNumber(item.weight, 1)} kg`] : []),
              ].join(" · ")}
              value={`${formatNumber(item.distance, 0)} km`}
              valueClassName={cn(
                "font-semibold tabular-nums",
                item.inUse ? "text-foreground" : "text-muted-foreground",
              )}
              className={item.inUse ? undefined : "text-muted-foreground"}
              onClick={() => setEditing(item)}
            />
          ))}
          {items.length === 0 && (
            <p className="px-4 py-4 text-muted-foreground">
              {isBike ? t("No bikes yet.") : t("No shoes yet.")}
            </p>
          )}
        </Card>
      )}
      {editing && (
        <EquipmentDialog
          kind={kind}
          item={editing === "new" ? null : editing}
          onClose={() => setEditing(null)}
          onSave={(input) =>
            save.mutate({ ...input, id: editing === "new" ? undefined : editing.id })
          }
          onDelete={remove.mutate}
        />
      )}
    </section>
  );
}
