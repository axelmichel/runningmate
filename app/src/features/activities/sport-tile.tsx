import { Activity } from "lucide-react";

import { SPORT_COLORS, VIEW_MODES, type ViewMode } from "./view-mode";

const TILES: Record<ViewMode, string> = {
  All: "var(--muted)",
  Running: "var(--tile-running)",
  Cycling: "var(--tile-cycling)",
  Walking: "var(--tile-walking)",
};

/** The sport of an activity as an icon; "All" stands for the other sports here. */
export function SportTile({ view, size = 42 }: { view: ViewMode; size?: number }) {
  const Icon = view === "All" ? Activity : VIEW_MODES.find(({ mode }) => mode === view)!.icon;
  return (
    <span
      className="flex shrink-0 items-center justify-center"
      style={{
        width: size,
        height: size,
        borderRadius: Math.round(size * 0.28),
        background: TILES[view],
        color: view === "All" ? "var(--muted-foreground)" : SPORT_COLORS[view],
      }}
    >
      <Icon style={{ width: size * 0.57, height: size * 0.57 }} />
    </span>
  );
}
