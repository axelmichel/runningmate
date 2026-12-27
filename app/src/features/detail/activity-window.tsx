import { useQuery } from "@tanstack/react-query";
import { getCurrentWindow } from "@tauri-apps/api/window";
import { useEffect, useEffectEvent, useState } from "react";
import { useTranslation } from "react-i18next";

import { ColumnsContext, useWindowWidth } from "@/hooks/use-frame";
import { useBackendEvents } from "@/hooks/use-backend-events";
import { api } from "@/lib/api";
import { columnsIn } from "@/lib/frame";
import { isMac } from "@/lib/platform";

import { ActivityView, type Tab } from "./activity-view";
import { useGuard } from "./use-unsaved-guard";

/** An activity in a window of its own, with the view of the main window. */
export function ActivityWindow({ activityId }: { activityId: number }) {
  // Renders again when the language changes, as `App` does.
  useTranslation();
  useBackendEvents();
  const guard = useGuard();
  const [tab, setTab] = useState<Tab | null>(null);
  const columns = columnsIn(useWindowWidth());
  const { data: info } = useQuery({ queryKey: ["appInfo"], queryFn: api.appInfo });

  // Closing it with unsaved edits asks first.
  const close = () => void getCurrentWindow().destroy();
  const onClose = useEffectEvent(() => guard(close));
  useEffect(() => {
    const unlisten = getCurrentWindow().onCloseRequested((event) => {
      event.preventDefault();
      onClose();
    });
    return () => {
      void unlisten.then((stop) => stop());
    };
  }, []);

  return (
    <div className="isolate flex h-svh flex-col overflow-hidden bg-page">
      {/* The window's own buttons lie over the top left on macOS. */}
      {isMac && <div data-tauri-drag-region className="h-7 shrink-0" />}
      <ColumnsContext value={columns}>
        <ActivityView
          activityId={activityId}
          dataDir={info?.dataDir}
          tab={tab}
          onTabChange={setTab}
          onDeleted={close}
        />
      </ColumnsContext>
    </div>
  );
}
