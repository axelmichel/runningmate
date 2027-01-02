import { useContext, useEffect } from "react";

import { BackSlotContext } from "@/components/back-slot";
import { CURRENT_PERIOD } from "@/components/navigation";
import { HeadActions } from "@/components/page-head";
import { Button } from "@/components/ui/button";

/**
 * The button in the page's head that leads back to the current day, week or month, also reached from
 * the menu. Without a `label` that is shown already, and there is none.
 */
export function BackToCurrent({ label, onBack }: { label: string | null; onBack: () => void }) {
  const backRef = useContext(BackSlotContext);
  useEffect(() => {
    if (!backRef || label === null) return;
    backRef.current = onBack;
    return () => {
      backRef.current = null;
    };
  });
  if (label === null) return null;
  return (
    <HeadActions>
      <Button
        variant="outline"
        title={`${label} (${CURRENT_PERIOD.shortcut})`}
        className="h-11 shrink-0 rounded-xl bg-card px-3.5 text-primary"
        onClick={onBack}
      >
        {label}
      </Button>
    </HeadActions>
  );
}
