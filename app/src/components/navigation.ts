import {
  Activity,
  CalendarCheck,
  Flag,
  Flame,
  HeartPulse,
  Image,
  Link2,
  Route,
  Search,
  SlidersHorizontal,
  type LucideIcon,
} from "lucide-react";

import { ChartLines, GaugeOnLine } from "@/components/icons";
import { tk } from "@/i18n";

/** The pages of the main window; the names are those of their menu items (src-tauri/src/menu.rs). */
export type Page =
  | "calendar"
  /** The former start page, below the entry of the new one until that has all of it. */
  | "dashboard"
  | "activities"
  | "daily-values"
  | "goals"
  | "training"
  | "segments"
  | "health"
  | "heatmap"
  | "gallery"
  | "compare";

/** What the sidebar and the menu open; "sync" and the last four are no pages (yet). */
export type Destination =
  Exclude<Page, "activities"> | "sync" | "search" | "settings" | "user" | "about";

/** `label` is a translation key; `shortcut` as macOS writes it, set in the menu. */
export type Entry = { id: Destination; label: string; icon: LucideIcon; shortcut: string };

/** The sidebar from top to bottom, named and ordered as on the iPhone. */
export const GROUPS: { label?: string; entries: Entry[] }[] = [
  {
    entries: [
      { id: "calendar", label: tk("Activities"), icon: Activity, shortcut: "⇧⌘D" },
      { id: "daily-values", label: tk("Daily values"), icon: HeartPulse, shortcut: "⇧⌘V" },
      { id: "sync", label: tk("Connections"), icon: Link2, shortcut: "⌘O" },
    ],
  },
  {
    label: tk("Plan"),
    entries: [
      { id: "goals", label: tk("Goals"), icon: Flag, shortcut: "⇧⌘O" },
      { id: "training", label: tk("Training"), icon: CalendarCheck, shortcut: "⇧⌘T" },
      { id: "segments", label: tk("Routes"), icon: Route, shortcut: "⇧⌘G" },
    ],
  },
  {
    // Only the desktop app has these.
    label: tk("Analyse"),
    entries: [
      { id: "health", label: tk("Fitness"), icon: GaugeOnLine, shortcut: "⇧⌘H" },
      { id: "heatmap", label: tk("Heatmap"), icon: Flame, shortcut: "⇧⌘M" },
      { id: "gallery", label: tk("Gallery"), icon: Image, shortcut: "⇧⌘P" },
      { id: "compare", label: tk("Compare"), icon: ChartLines, shortcut: "⇧⌘C" },
    ],
  },
];

/** At the bottom of the sidebar. */
export const FOOTER: Entry[] = [
  { id: "search", label: tk("Search"), icon: Search, shortcut: "⌘F" },
  { id: "settings", label: tk("Settings"), icon: SlidersHorizontal, shortcut: "⌘," },
];

/** Translation key of a page's title, the name of its entry. */
export function pageTitle(page: Page): string {
  if (page === "dashboard") return tk("Dashboard");
  // The list of activities has no entry of its own, only those per sport.
  const id = page === "activities" ? "calendar" : page;
  return GROUPS.flatMap((group) => group.entries).find((entry) => entry.id === id)!.label;
}
