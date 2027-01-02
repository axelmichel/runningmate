import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import { t } from "@/i18n";
import { formatDateTime, formatNumber } from "@/lib/format";

/** How many daily values the iPhone sent, or how to get some. */
export function dailyValuesStored(info: DailyValuesInfo): string {
  return info.days === 0
    ? t("None stored. You can switch them on in RunningMate on the iPhone, under Connections.")
    : t("{{count}} days, as of {{date}}", {
        count: info.days,
        days: formatNumber(info.days),
        date: formatDateTime(info.asOf),
      });
}
