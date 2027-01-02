import type { ActivityDetail } from "@/bindings/ActivityDetail";
import type { ConnectorLink } from "@/bindings/ConnectorLink";
import { sourceLabel } from "@/features/activities/source-label";
import { dayTitle, timeOfDay } from "@/features/calendar/period-texts";
import { localDay } from "@/features/dashboard/dashboard";
import { t } from "@/i18n";

export type SyncedWith = {
  kind: "iphone" | "garmin" | "file";
  name: string;
  /** What is known of the exchange. */
  text: string;
  /** Where the activity comes from, as opposed to where it went. */
  isSource: boolean;
  isUploaded: boolean;
  /** The source's own ID. */
  sourceId: string | null;
  /** Its page in Garmin Connect. */
  garminId: string | null;
};

/** "today, 9:20 AM" or "Thu, Dec 24, 9:20 AM" */
export function momentOf(time: number, today: string): string {
  const day = localDay(new Date(time * 1000));
  const values = { time: timeOfDay(time) };
  return day === today
    ? t("today, {{time}}", values)
    : t("{{day}}, {{time}}", { ...values, day: dayTitle(day, today) });
}

/** Where an activity came from, and that it is in Garmin Connect. Claims no more than is known. */
export function syncedWith(
  {
    source,
    sourceId,
    fromIphone,
    addedAt,
  }: Pick<ActivityDetail, "source" | "sourceId" | "fromIphone" | "addedAt">,
  links: ConnectorLink[],
  today: string,
): SyncedWith[] {
  const garmin = links.find((link) => link.connector === "garmin");
  // The one the iPhone passed on has a row of its own for Garmin.
  const isFromGarmin = source === "garmin" && !fromIphone;
  const rows: SyncedWith[] = [];
  if (source) {
    const at = addedAt === null ? null : momentOf(addedAt, today);
    const [received, imported] = at
      ? [t("Received {{when}}", { when: at }), t("Imported {{when}}", { when: at })]
      : [t("received"), t("imported")];
    rows.push({
      kind: fromIphone ? "iphone" : isFromGarmin ? "garmin" : "file",
      name: fromIphone ? "iPhone" : sourceLabel(source),
      text: fromIphone ? `${sourceLabel(source)} · ${received}` : imported,
      isSource: true,
      isUploaded: false,
      sourceId,
      garminId: isFromGarmin ? (garmin?.remoteId ?? null) : null,
    });
  }
  if (garmin && !isFromGarmin) {
    const isUploaded = garmin.direction === "export";
    rows.push({
      kind: "garmin",
      name: "Garmin Connect",
      // Garmin may also know an activity that came from elsewhere. Without a time, Garmin had it
      // already when it was to be uploaded, or the time was lost.
      text: !isUploaded
        ? ""
        : garmin.linkedAt === null
          ? t("has this activity")
          : t("Uploaded {{when}}", { when: momentOf(garmin.linkedAt, today) }),
      isSource: false,
      isUploaded,
      sourceId: null,
      garminId: garmin.remoteId,
    });
  }
  return rows;
}
