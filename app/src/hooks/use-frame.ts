import { createContext, useContext, useState, useSyncExternalStore } from "react";

import {
  columnsBeside,
  hasRoomForSidebar,
  panelState,
  sidebarOpenAtFirst,
  type Columns,
  type PanelChoice,
} from "@/lib/frame";

const SIDEBAR_STORAGE_KEY = "runningmate-sidebar";
const DETAILS_STORAGE_KEY = "runningmate-details-panel";

function onResize(callback: () => void) {
  window.addEventListener("resize", callback);
  return () => window.removeEventListener("resize", callback);
}

export function useWindowWidth(): number {
  const width = () => window.innerWidth;
  return useSyncExternalStore(onResize, width, width);
}

export type SidePanel = { open: boolean; floats: boolean; setOpen: (open: boolean) => void };

/** A panel at the side. Its choice is kept under `key`, but only the one made with room for it. */
function useSidePanel(key: string, hasRoom: boolean, openAtFirst: boolean): SidePanel {
  const [choice, setChoice] = useState<PanelChoice>(() => {
    const stored = localStorage.getItem(key);
    return stored === "open" || stored === "closed" ? stored : null;
  });
  const [peeking, setPeeking] = useState(false);
  // Closed again whenever the room comes or goes.
  const [hadRoom, setHadRoom] = useState(hasRoom);
  if (hadRoom !== hasRoom) {
    setHadRoom(hasRoom);
    setPeeking(false);
  }

  const setOpen = (open: boolean) => {
    if (!hasRoom) return setPeeking(open);
    const next = open ? "open" : "closed";
    localStorage.setItem(key, next);
    setChoice(next);
  };
  return { ...panelState(hasRoom, choice, openAtFirst, peeking), setOpen };
}

/** The sidebar, the columns beside it and the details panel, which is the third column of the list. */
export function useFrame(): { sidebar: SidePanel; details: SidePanel; columns: Columns } {
  const width = useWindowWidth();
  const sidebar = useSidePanel(
    SIDEBAR_STORAGE_KEY,
    hasRoomForSidebar(width),
    sidebarOpenAtFirst(width),
  );
  const columns = columnsBeside(width, sidebar.open);
  const details = useSidePanel(DETAILS_STORAGE_KEY, columns === 3, true);
  return { sidebar, details, columns };
}

/** How many columns the page has room for. */
export const ColumnsContext = createContext<Columns>(3);

export const useColumns = () => useContext(ColumnsContext);
