import { useQuery } from "@tanstack/react-query";
import { Link2, Smartphone } from "lucide-react";
import { useState } from "react";

import { Switch } from "@/components/choice";
import { PageBody } from "@/components/page";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { dailyValuesStored } from "@/features/settings/daily-values-text";
import { t } from "@/i18n";
import { api } from "@/lib/api";

type Range = "day" | "week" | "month";

/**
 * The daily values the iPhone sends. The values themselves aren't shown yet: the page tells what is
 * stored, or how to get them here.
 */
export function DailyValuesPage({
  isPaired,
  onConnect,
}: {
  /** Whether an iPhone is paired, `undefined` until that is known. */
  isPaired: boolean | undefined;
  onConnect: () => void;
}) {
  const [range, setRange] = useState<Range>("day");
  const { data: info } = useQuery({ queryKey: ["dailyValues"], queryFn: api.dailyValuesInfo });

  return (
    <PageBody>
      <Switch
        label={t("View")}
        options={[
          { value: "day", label: t("Day") },
          { value: "week", label: t("Week") },
          { value: "month", label: t("Month") },
        ]}
        value={range}
        onChange={setRange}
      />
      {info && isPaired !== undefined && (
        <Card className="mx-auto mt-[70px] w-[520px] max-w-full items-center gap-3 px-6 py-10 text-center">
          <span className="flex size-16 items-center justify-center rounded-[20px] bg-muted text-primary">
            <Smartphone className="size-7" />
          </span>
          <h2 className="mt-1.5 text-[22px] leading-7 font-semibold">
            {info.days > 0 ? t("Daily values from the iPhone") : t("No daily values yet")}
          </h2>
          <p className="text-[15px] leading-[22px] text-muted-foreground">
            {info.days > 0 || isPaired
              ? dailyValuesStored(info)
              : t(
                  "Steps, sleep, resting heart rate, HRV, weight and VO2max come from Apple Health on your iPhone. Pair it in the same Wi-Fi. The values go directly to this Mac.",
                )}
          </p>
          {info.days === 0 && !isPaired && (
            <Button
              className="h-11 gap-2 rounded-xl px-4 text-[15px] font-semibold"
              onClick={onConnect}
            >
              <Link2 className="size-[18px]" />
              {t("Pair iPhone")}
            </Button>
          )}
        </Card>
      )}
    </PageBody>
  );
}
