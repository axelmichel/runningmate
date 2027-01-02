import type { SystemSettings } from "@/bindings/SystemSettings";
import { Card } from "@/components/ui/card";
import { Checkbox } from "@/components/ui/checkbox";
import { PANEL_BOXES, PANEL_SPORTS, hiddenBoxes, withBox } from "@/features/activities/panel-boxes";
import { SPORT_COLORS, VIEW_MODES, sportName } from "@/features/activities/view-mode";
import { SectionHead } from "@/features/calendar/section";
import { t } from "@/i18n";

import type { SaveSettings } from "./use-settings";

/** Which boxes show beside the activity list and in the overview of an activity, per sport. */
export function PanelSection({
  settings,
  onSave,
}: {
  settings: SystemSettings;
  onSave: SaveSettings;
}) {
  const sports = PANEL_SPORTS.map((sport) => {
    const { icon } = VIEW_MODES.find(({ mode }) => mode === sport)!;
    return { sport, Icon: icon, name: sportName(sport) };
  });
  return (
    <section aria-label={t("Fields per sport")} className="grid gap-3.5">
      <SectionHead title={t("Fields per sport")} />
      <Card className="rounded-[18px] px-4 py-2">
        {/* A grid rather than a table: every cell of a sport column centred on the same line. */}
        <div
          role="table"
          aria-label={t("Fields per sport")}
          className="grid grid-cols-[minmax(0,1fr)_repeat(3,44px)] text-sm"
        >
          <div role="row" className="contents">
            <span
              role="columnheader"
              className="py-1 text-[13px] leading-[17px] text-muted-foreground"
            >
              {t("beside the list and in the overview")}
            </span>
            {sports.map(({ sport, Icon, name }) => (
              <span
                key={sport}
                role="columnheader"
                aria-label={name}
                title={name}
                className="flex items-center justify-center"
                style={{ color: SPORT_COLORS[sport] }}
              >
                <Icon className="size-[18px]" />
              </span>
            ))}
          </div>
          {PANEL_BOXES.map(({ box, label }) => (
            <div key={box} role="row" className="contents">
              <span role="rowheader" className="flex min-h-10 items-center border-t py-1">
                {t(label)}
              </span>
              {sports.map(({ sport, name }) => (
                <span key={sport} role="cell" className="flex items-center justify-center border-t">
                  <Checkbox
                    aria-label={`${t(label)} · ${name}`}
                    checked={!hiddenBoxes(settings, sport).includes(box)}
                    onCheckedChange={(checked) =>
                      onSave((current) => ({
                        activity_panel_hidden: withBox(
                          current.activity_panel_hidden,
                          sport,
                          box,
                          checked === true,
                        ),
                      }))
                    }
                  />
                </span>
              ))}
            </div>
          ))}
        </div>
      </Card>
      <p className="text-[13px] leading-[18px] text-muted-foreground">
        {t("Photos, comment and summary only show beside the activity list.")}
      </p>
    </section>
  );
}
