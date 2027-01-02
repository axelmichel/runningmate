import type { ReactNode } from "react";

import type { DailyKind } from "@/bindings/DailyKind";
import { Choices } from "@/components/choice";
import { Card } from "@/components/ui/card";
import { Sheet, SheetContent, SheetDescription, SheetTitle } from "@/components/ui/sheet";
import i18n, { t } from "@/i18n";

// The texts of the iPhone app, so both explain the same.
import explanations from "../../../../mobile/assets/value_explanations.json";

import { LOWEST_EXAMPLE, exampleFill } from "./example-fill";
import { DayFill } from "./parts";
import { MONTH_KINDS, kindName, kindOptions } from "./value-texts";

const textsOf = (language: string) =>
  explanations[language === "de" || language === "fr" ? language : "en"];

function Part({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="grid gap-1 text-[15px] leading-[22px] text-muted-foreground">
      <h3 className="text-[15px] leading-5 font-semibold text-foreground">{title}</h3>
      {children}
    </section>
  );
}

/** What a kind of value means, without any value of the user. */
export function Explanation({ kind }: { kind: DailyKind }) {
  const texts = textsOf(i18n.language);
  const own = texts.values[kind];
  return (
    <div className="grid gap-3.5">
      <Card className="gap-[18px] rounded-[18px] px-4 py-[18px]">
        <div className="grid gap-1">
          <h2 className="text-[22px] leading-7 font-semibold tracking-[-0.01em]">
            {kindName(kind)}
          </h2>
          <p className="text-base leading-[23px]">{own.summary}</p>
        </div>
        <Part title={texts.meaningTitle}>
          <p>{own.meaning}</p>
        </Part>
        <Part title={texts.calendarTitle}>
          <p>{own.calendar}</p>
          <div className="flex flex-wrap gap-x-[22px] gap-y-2.5 pt-1.5">
            {[
              { name: texts.low, value: LOWEST_EXAMPLE },
              { name: texts.medium, value: 0.55 },
              { name: texts.monthHigh, value: 1 },
              { name: texts.noValue, value: null },
            ].map(({ name, value }) => (
              <div key={name} className="grid justify-items-center gap-[5px] text-xs">
                <DayFill fill={value === null ? null : exampleFill(kind, value)} />
                {name}
              </div>
            ))}
          </div>
        </Part>
        <Part title={texts.numbersTitle}>
          <dl className="grid grid-cols-[104px_minmax(0,1fr)] gap-x-2.5 gap-y-1.5 text-sm leading-5">
            {[
              { name: t("Highest"), text: texts.highest },
              { name: t("Lowest"), text: texts.lowest },
              { name: t("Change"), text: texts.change },
            ].map(({ name, text }) => (
              <div key={name} className="contents">
                <dt className="font-medium text-foreground">{name}</dt>
                <dd>{text}</dd>
              </div>
            ))}
          </dl>
        </Part>
        <Part title={texts.sourceTitle}>
          <p>{own.source}</p>
        </Part>
        <p className="rounded-[14px] bg-muted px-3.5 py-3 text-sm">{own.note}</p>
      </Card>
      <p className="text-[13px] leading-[19px] text-muted-foreground">{texts.disclaimer}</p>
    </div>
  );
}

/** The same beside the page, for any kind. */
export function ExplanationBar({
  kind,
  onKind,
  onClose,
}: {
  /** `null` while it is closed. */
  kind: DailyKind | null;
  onKind: (kind: DailyKind) => void;
  onClose: () => void;
}) {
  return (
    <Sheet open={kind !== null} onOpenChange={(open) => !open && onClose()}>
      <SheetContent className="overflow-y-auto bg-page p-4 data-[side=right]:w-[420px] data-[side=right]:sm:max-w-[420px]">
        <SheetTitle className="pr-10 text-xl font-semibold">{t("Values explained")}</SheetTitle>
        <SheetDescription className="sr-only">{t("What the value means")}</SheetDescription>
        {kind !== null && (
          <>
            <Choices
              label={t("Value")}
              options={kindOptions(MONTH_KINDS)}
              value={kind}
              onChange={onKind}
            />
            <Explanation kind={kind} />
          </>
        )}
      </SheetContent>
    </Sheet>
  );
}
