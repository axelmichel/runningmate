import { useContext, useEffect, useEffectEvent, useState } from "react";
import { createPortal } from "react-dom";

import { ActivitySlotContext } from "./activity-slot";
import { ActivityView, type Tab } from "./activity-view";
import { useGuard } from "./use-unsaved-guard";

/**
 * An activity as a page of the main window. The page it was opened from stays as it is below it,
 * so going back finds the list, its place and what was picked. Leaving with unsaved edits asks
 * first.
 */
export function ActivityPage({
  activityId,
  onClose,
  onPrevious,
  onNext,
  onDeleted,
  dataDir,
}: {
  activityId: number | null;
  onClose: () => void;
  /** Move to the previous/next activity in the order of the page; omitted at the ends. */
  onPrevious?: () => void;
  onNext?: () => void;
  /** Called with the activity deleted here, after it was closed. */
  onDeleted?: (id: number) => void;
  dataDir?: string;
}) {
  const { element, onOpened } = useContext(ActivitySlotContext);
  const guard = useGuard();
  // The tab the user picked stays selected while moving between activities.
  const [tab, setTab] = useState<Tab | null>(null);
  const close = () => {
    setTab(null);
    onClose();
  };

  // Whatever else is opened, such as another page, closes it.
  const isOpen = activityId !== null;
  const closeFromOutside = useEffectEvent(close);
  useEffect(() => {
    if (!isOpen) return;
    onOpened(() => closeFromOutside());
    return () => onOpened(null);
  }, [isOpen, onOpened]);

  if (activityId === null || !element) return null;
  return createPortal(
    <div data-slot="activity-page" className="absolute inset-0 flex flex-col bg-page">
      <ActivityView
        activityId={activityId}
        dataDir={dataDir}
        tab={tab}
        onTabChange={setTab}
        onBack={() => guard(close)}
        onPrevious={onPrevious && (() => guard(onPrevious))}
        onNext={onNext && (() => guard(onNext))}
        onDeleted={() => {
          close();
          onDeleted?.(activityId);
        }}
      />
    </div>,
    element,
  );
}
