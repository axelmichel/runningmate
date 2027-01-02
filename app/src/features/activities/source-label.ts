import { t } from "@/i18n";

/** Name of an activity's source as shown in its details. */
export function sourceLabel(source: string): string {
  if (source === "garmin") return "Garmin Connect";
  if (source === "apple_health" || source === "healthkit") return "Apple Health";
  if (source === "file") return t("File import");
  return source;
}
