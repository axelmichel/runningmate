import type { GalleryItem } from "@/bindings/GalleryItem";
import { t } from "@/i18n";

/** "5 photos", "2 videos" or "8 photos and videos", by what there is among them. */
export function mediaCount(items: GalleryItem[]): string {
  const count = items.length;
  const videos = items.filter((item) => item.media.mediaType === "video").length;
  if (count > 0 && videos === 0) return t("{{count}} photo", { count });
  if (count > 0 && videos === count) return t("{{count}} video", { count });
  return t("{{count}} photos and videos", { count });
}
