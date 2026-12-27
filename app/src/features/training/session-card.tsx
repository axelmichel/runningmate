import { useQuery } from "@tanstack/react-query";
import { useState } from "react";

import { Card } from "@/components/ui/card";
import { SessionMark } from "@/features/calendar/session-mark";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { SessionDialog } from "./session-dialog";
import {
  KIND_LABELS,
  VERDICT_COLORS,
  VERDICT_LABELS,
  comparison,
  whyDifferent,
} from "./training-math";
import { useActivitySession } from "./use-training";

/** The training session an activity did: what was planned beside what was run, and why it differs. */
export function SessionCard({ activityId }: { activityId: number }) {
  const [isOpen, setOpen] = useState(false);
  const { data: found } = useActivitySession(activityId);
  const { data: user } = useQuery({ queryKey: ["user"], queryFn: api.getUser, enabled: !!found });
  if (!found) return null;
  const { planId, planName, status } = found;
  const { session, check } = status;
  const why = whyDifferent(status);
  return (
    <Card className="gap-2.5 rounded-[18px] p-4">
      <div className="flex flex-wrap items-center justify-between gap-x-2.5 gap-y-1.5">
        <div title={planName}>
          <h3 className="text-[17px] leading-6 font-semibold">{t("Training")}</h3>
          <div className="text-[13px] leading-[18px] text-muted-foreground">
            {t("{{kind}}, week {{n}}", { kind: t(KIND_LABELS[session.kind]), n: session.week + 1 })}
          </div>
        </div>
        <span
          className={`flex items-center gap-1.5 text-sm font-semibold ${VERDICT_COLORS[check.verdict]}`}
        >
          <SessionMark verdict={check.verdict} size={20} />
          {t(VERDICT_LABELS[check.verdict])}
        </span>
      </div>
      <table className="w-full text-[15px] tabular-nums">
        <thead>
          <tr className="h-[26px] text-[13px] text-muted-foreground">
            <td />
            <th className="px-2 text-left font-normal">{t("planned")}</th>
            <th className="text-right font-normal">{t("run")}</th>
            <td className="w-7" />
          </tr>
        </thead>
        <tbody>
          {comparison(status, user?.zones?.upper[1]).map(({ name, planned, run, sign }) => (
            <tr key={name} className="h-11 border-t">
              <th className="text-left text-sm font-normal text-muted-foreground">{name}</th>
              <td className="px-2">{planned}</td>
              <td className="text-right font-semibold whitespace-nowrap">{run}</td>
              <td>
                {sign && (
                  <span
                    role="img"
                    aria-label={sign === "done" ? t("as planned") : t("not as planned")}
                    className="flex justify-end"
                  >
                    <SessionMark verdict={sign} size={18} />
                  </span>
                )}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
      {why && <p className="text-sm leading-5">{why}</p>}
      <button
        type="button"
        className="w-fit rounded text-sm font-semibold text-primary outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={() => setOpen(true)}
      >
        {t("Open session")}
      </button>
      <SessionDialog
        open={isOpen}
        status={status}
        planId={planId}
        date={session.date}
        onClose={() => setOpen(false)}
      />
    </Card>
  );
}
