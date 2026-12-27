import { Bike, LayoutGrid, type LucideIcon } from "lucide-react";

import type { ViewMode } from "@/bindings/ViewMode";
import { PersonRunning, PersonWalking } from "@/components/icons";
import { t, tk } from "@/i18n";

export type { ViewMode };

/** The sports to choose from; `label` is a translation key. */
export const VIEW_MODES: { mode: ViewMode; label: string; icon: LucideIcon }[] = [
  { mode: "All", label: tk("All"), icon: LayoutGrid },
  { mode: "Running", label: tk("Runs"), icon: PersonRunning },
  { mode: "Cycling", label: tk("Rides"), icon: Bike },
  { mode: "Walking", label: tk("Walks"), icon: PersonWalking },
];

const SPORT_NAMES: Record<ViewMode, string> = {
  All: tk("All"),
  Running: tk("Running"),
  Cycling: tk("Cycling"),
  Walking: tk("Walking"),
};
/** The name of a sport as on the iPhone, rather than of its activities; `All` for all of them. */
export const sportName = (view: ViewMode) => t(SPORT_NAMES[view], { context: "sport" });

/** One colour per sport, as in the charts; `All` uses the primary colour. */
export const SPORT_COLORS: Record<ViewMode, string> = {
  All: "var(--primary)",
  Running: "var(--sport-running)",
  Cycling: "var(--sport-cycling)",
  Walking: "var(--sport-walking)",
};
