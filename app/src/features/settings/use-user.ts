import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";

import type { User } from "@/bindings/User";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { profileInput } from "./validation";
import { invalidateZones } from "./zones";

/** What can be entered about the user. */
export type Details = Omit<User, "id" | "zones">;

/** Before anything was entered; the zones are as those of a new user in the backend. */
export const NOBODY: Details = {
  name: null,
  weight: null,
  height: null,
  birthday: null,
  gender: null,
  hrMin: null,
  hrMax: null,
  vo2max: null,
  zoneMethod: "custom",
  customZones: null,
};

/** Text of a detail as it is typed; empty without one. */
export const typedDetail = (value: string | number | null) => value?.toString() ?? "";

/** Saves `change` with the command it belongs to, which takes the details beside it, too. */
function store(change: Partial<Details>, next: Details): Promise<User> {
  // Stored as 0 by earlier versions.
  const vo2max = next.vo2max || null;
  const { hrMin, hrMax } = next;
  if ("zoneMethod" in change)
    return api.saveHeartRateZones({
      vo2max: vo2max ?? 0,
      hrMin,
      hrMax,
      method: next.zoneMethod,
      // Kept as they are when missing.
      zones: change.customZones ?? undefined,
    });
  if ("hrMin" in change || "hrMax" in change || "vo2max" in change)
    return api.saveHeartRates({ hrMin, hrMax, vo2max });
  const form = {
    name: typedDetail(next.name),
    weight: typedDetail(next.weight),
    height: typedDetail(next.height),
    birthday: typedDetail(next.birthday),
  };
  return api.saveUser(profileInput(form, next.gender));
}

/** What the user entered, and how to change some of it; the rest stays as last loaded. */
export function useUser() {
  const queryClient = useQueryClient();
  const { data, isPending, error } = useQuery({ queryKey: ["user"], queryFn: api.getUser });
  const save = useMutation({
    // One after another, so that none brings back what the one before changed.
    scope: { id: "user" },
    mutationFn: (change: Partial<Details>) => {
      // Not the ones shown: the iPhone may have changed them since.
      const current = queryClient.getQueryData<User | null>(["user"]);
      return store(change, { ...NOBODY, ...current, ...change });
    },
    onSuccess: (saved) => {
      queryClient.setQueryData(["user"], saved);
      // Without entered heart rates the zones follow age and sex.
      invalidateZones(queryClient);
    },
    onError: (e) => toast.error(t("Could not save: {{error}}", { error: String(e) })),
  });
  return { user: data ?? null, isPending, error, save };
}
