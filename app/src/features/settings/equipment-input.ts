import type { Equipment } from "@/bindings/Equipment";

export type EquipmentInput = Pick<Equipment, "name" | "weight" | "inUse">;

/** What is saved of the entries, `null` while they can't be; the weight is that of a bike. */
export function equipmentInput({ name, weight, inUse }: EquipmentInput): EquipmentInput | null {
  if (name.trim() === "" || (weight !== null && !(weight > 0 && weight < 50))) return null;
  return { name: name.trim(), weight, inUse };
}
