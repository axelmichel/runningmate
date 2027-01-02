import { describe, expect, it } from "vitest";

import { columnsBeside, hasRoomForSidebar, panelState, sidebarOpenAtFirst } from "./frame";

describe("the window sizes", () => {
  it.each([
    // window, sidebar open, columns
    [960, false, 2],
    [1271, false, 2],
    [1272, false, 3],
    [1280, false, 3],
    [1280, true, 2],
    [1431, true, 2],
    [1432, true, 3],
    [1440, true, 3],
  ])("at %i px with the sidebar open: %s there are %i columns", (width, open, columns) => {
    expect(columnsBeside(width, open)).toBe(columns);
  });

  it("put the sidebar beside the content from 1200 px on", () => {
    expect([1199, 1200].map(hasRoomForSidebar)).toEqual([false, true]);
  });

  it("start with the sidebar open only where three columns fit beside it", () => {
    expect([1280, 1431, 1432].map(sidebarOpenAtFirst)).toEqual([false, false, true]);
  });
});

describe("a panel at the side", () => {
  it.each(["open", "closed", null] as const)("ignores the choice %s without room", (choice) => {
    expect(panelState(false, choice, true, false)).toEqual({ open: false, floats: false });
    expect(panelState(false, choice, true, true)).toEqual({ open: true, floats: true });
  });

  it("follows the choice with room for it", () => {
    expect(panelState(true, "open", false, false)).toEqual({ open: true, floats: false });
    expect(panelState(true, "closed", true, true)).toEqual({ open: false, floats: false });
    expect(panelState(true, null, true, false)).toEqual({ open: true, floats: false });
    expect(panelState(true, null, false, false)).toEqual({ open: false, floats: false });
  });
});
