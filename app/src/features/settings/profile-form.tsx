import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { toast } from "sonner";

import type { Gender } from "@/bindings/Gender";
import type { User } from "@/bindings/User";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate } from "@/lib/format";

import { isBirthday, profileInput, validateProfile, type ProfileForm } from "./validation";
import { invalidateZones } from "./zones";

const FIELDS: { key: keyof ProfileForm; label: string; type?: string }[] = [
  { key: "name", label: tk("Name") },
  { key: "birthday", label: tk("Birthday"), type: "date" },
  { key: "weight", label: tk("Weight (kg)"), type: "number" },
  { key: "height", label: tk("Height (cm)"), type: "number" },
  { key: "hrMin", label: tk("Resting heart rate (bpm)"), type: "number" },
  { key: "hrMax", label: tk("Maximum heart rate (bpm)"), type: "number" },
];

/** For the select, which has no empty value. */
const NO_GENDER = "none";

const GENDERS: [Gender | typeof NO_GENDER, string][] = [
  [NO_GENDER, tk("Not specified")],
  ["female", tk("Female")],
  ["male", tk("Male")],
];

/** General user data. */
export function ProfileFormView({ user }: { user: User | null }) {
  const queryClient = useQueryClient();
  // Only what was edited: the iPhone can change the other fields while the form is open.
  const [edits, setEdits] = useState<Partial<ProfileForm>>({});
  const form: ProfileForm = {
    name: user?.name ?? "",
    weight: user?.weight?.toString() ?? "",
    height: user?.height?.toString() ?? "",
    birthday: user?.birthday ?? "",
    hrMin: user?.hrMin?.toString() ?? "",
    hrMax: user?.hrMax?.toString() ?? "",
    ...edits,
  };
  // Only used to compare VO2max with people of the same age and sex.
  const [editedGender, setEditedGender] = useState<Gender | null>();
  const gender = editedGender === undefined ? (user?.gender ?? null) : editedGender;
  const [touched, setTouched] = useState(false);
  const errors = validateProfile(form);
  const valid = Object.keys(errors).length === 0;

  const save = useMutation({
    mutationFn: () => api.saveUser(profileInput(form, gender)),
    onSuccess: (saved) => {
      queryClient.setQueryData(["user"], saved);
      setEdits({});
      setEditedGender(undefined);
      // Zones from % of max or Karvonen follow the heart rates of the profile.
      invalidateZones(queryClient);
      toast.success(t("Profile saved"));
    },
    onError: (error) => toast.error(t("Could not save: {{error}}", { error: String(error) })),
  });

  return (
    <form
      className="grid max-w-xl gap-4"
      onSubmit={(event) => {
        event.preventDefault();
        setTouched(true);
        if (valid) save.mutate();
      }}
    >
      <div className="grid gap-4 sm:grid-cols-2">
        {FIELDS.map(({ key, label, type }) => (
          <div key={key} className="grid content-start gap-1.5">
            <Label htmlFor={`profile-${key}`}>{t(label)}</Label>
            <Input
              id={`profile-${key}`}
              type={type}
              value={form[key]}
              aria-invalid={touched && Boolean(errors[key])}
              onChange={(event) => setEdits({ ...edits, [key]: event.target.value })}
            />
            {/* The date field follows the system's language, not the app's. */}
            {key === "birthday" && isBirthday(form.birthday) && (
              <p className="text-xs text-muted-foreground">
                {/* Without a zone the time is local, so the day stays the same. */}
                {formatDate(new Date(`${form.birthday}T00:00`).getTime() / 1000)}
              </p>
            )}
            {touched && errors[key] && <p className="text-xs text-destructive">{t(errors[key])}</p>}
          </div>
        ))}
        <div className="grid gap-1.5">
          <Label htmlFor="profile-gender">{t("Sex")}</Label>
          <Select
            value={gender ?? NO_GENDER}
            onValueChange={(value) =>
              setEditedGender(value === NO_GENDER ? null : (value as Gender))
            }
          >
            <SelectTrigger id="profile-gender" className="w-full">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              {GENDERS.map(([value, label]) => (
                <SelectItem key={value} value={value}>
                  {t(label)}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
          <p className="text-xs text-muted-foreground">
            {t("Compares your cardio fitness with people of your age and sex.")}
          </p>
        </div>
      </div>
      <p className="text-xs text-muted-foreground">
        {t(
          "All details are optional. Your age is calculated from the birthday. Save the profile once to set heart-rate zones, shoes and bikes.",
        )}
      </p>
      <div>
        <Button type="submit" disabled={save.isPending}>
          {t("Save")}
        </Button>
      </div>
    </form>
  );
}
