import { lazy, type ComponentType } from "react";

// The pages besides the calendar are loaded when first shown, so their charts and maps are not
// part of what the app loads to start.

/** The page `load` gives, loaded when first shown. */
const page = <P extends object>(load: () => Promise<ComponentType<P>>) =>
  lazy(async () => ({ default: await load() }));

export const ComparePage = page(
  async () => (await import("@/features/compare/compare-page")).ComparePage,
);
export const ConnectionsPage = page(
  async () => (await import("@/features/connectors/connections-page")).ConnectionsPage,
);
export const DailyValuesPage = page(
  async () => (await import("@/features/daily-values/daily-values-page")).DailyValuesPage,
);
export const GalleryPage = page(
  async () => (await import("@/features/gallery/gallery-page")).GalleryPage,
);
export const GoalsPage = page(async () => (await import("@/features/goals/goals-page")).GoalsPage);
export const HealthPage = page(
  async () => (await import("@/features/health/health-page")).HealthPage,
);
export const RouteHeatmapPage = page(
  async () => (await import("@/features/route-heatmap/route-heatmap-page")).RouteHeatmapPage,
);
export const SegmentsPage = page(
  async () => (await import("@/features/segments/segments-page")).SegmentsPage,
);
export const SettingsPage = page(
  async () => (await import("@/features/settings/settings-page")).SettingsPage,
);
export const TrainingPage = page(
  async () => (await import("@/features/training/training-page")).TrainingPage,
);
