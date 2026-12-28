import { readFileSync } from "node:fs";

import { expect, it } from "vitest";

import { CURRENT_PERIOD, FOOTER, GROUPS } from "./navigation";

const SYMBOLS = { CmdOrCtrl: "⌘", Shift: "⇧" };

it("names the shortcuts the menu has", () => {
  const menu = readFileSync(new URL("../../src-tauri/src/menu.rs", import.meta.url), "utf8");
  const shortcuts = new Map(
    [...menu.matchAll(/\("([a-z-]+)", Some\("([^"]+)"\)\)/g)].map(([, id, keys]) => {
      const parts = keys.split("+");
      const letter = parts.pop()!;
      // macOS writes the command key last.
      const held = parts.map((part) => SYMBOLS[part as keyof typeof SYMBOLS]).reverse();
      return [id, held.join("") + letter];
    }),
  );
  const entries = [...GROUPS.flatMap((group) => group.entries), ...FOOTER, CURRENT_PERIOD];
  expect(new Map(entries.map(({ id, shortcut }) => [id, shortcut]))).toEqual(shortcuts);
});
