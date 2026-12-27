/** The rule for the window sizes: what the frame looks like at a width, in pixels. */

export const SIDEBAR_WIDTH = 232;
export const SIDEBAR_WIDTH_COLLAPSED = 72;
/** From this window width on the open sidebar stands beside the content; below it lies over it. */
const ROOM_FOR_SIDEBAR = 1200;
/** From this width beside the sidebar on, pages have three columns. */
const ROOM_FOR_THREE_COLUMNS = 1200;

export type Columns = 2 | 3;
/** What the user chose for a panel at the side while there was room for it. */
export type PanelChoice = "open" | "closed" | null;

export const hasRoomForSidebar = (windowWidth: number) => windowWidth >= ROOM_FOR_SIDEBAR;

/** Columns with this much room for them. */
export const columnsIn = (width: number): Columns => (width >= ROOM_FOR_THREE_COLUMNS ? 3 : 2);

/** Columns of the pages. Where the open sidebar lies over the content there are two either way. */
export function columnsBeside(windowWidth: number, sidebarOpen: boolean): Columns {
  const sidebar = sidebarOpen ? SIDEBAR_WIDTH : SIDEBAR_WIDTH_COLLAPSED;
  return columnsIn(windowWidth - sidebar);
}

/** Until the user chooses, the sidebar is open where three columns fit beside it. */
export const sidebarOpenAtFirst = (windowWidth: number) => columnsBeside(windowWidth, true) === 3;

/**
 * Whether a panel at the side is open, and whether it lies over the content. With room for it the
 * choice counts, else only that it was just opened (`peeking`).
 */
export function panelState(
  hasRoom: boolean,
  choice: PanelChoice,
  openAtFirst: boolean,
  peeking: boolean,
): { open: boolean; floats: boolean } {
  if (!hasRoom) return { open: peeking, floats: peeking };
  return { open: choice === null ? openAtFirst : choice === "open", floats: false };
}
