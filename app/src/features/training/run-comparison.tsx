import { useQuery } from "@tanstack/react-query";

import type { SessionStatus } from "@/bindings/SessionStatus";
import type { Verdict } from "@/bindings/Verdict";
import { SessionMark } from "@/features/calendar/session-mark";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { cn } from "@/lib/utils";

import { VERDICT_COLORS, VERDICT_LABELS, comparison } from "./training-math";

/** How a session went, with its sign. */
export function VerdictLabel({ verdict }: { verdict: Verdict }) {
  return (
    <span
      className={cn("flex items-center gap-1.5 text-sm font-semibold", VERDICT_COLORS[verdict])}
    >
      <SessionMark verdict={verdict} size={20} />
      {t(VERDICT_LABELS[verdict])}
    </span>
  );
}

/** What was planned beside what was run. */
export function RunComparison({ status }: { status: SessionStatus }) {
  const { data: user } = useQuery({ queryKey: ["user"], queryFn: api.getUser });
  return (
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
  );
}
