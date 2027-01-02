import { expect, it, vi } from "vitest";

import { element, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", () => ({ useQuery: () => ({ data: undefined }) }));
const status = {
  session: { id: 5, date: "2026-12-24", week: 0, kind: "easy", distance: 6, pace: null },
  run: null,
  check: { verdict: "done" },
};
vi.mock("./use-training", () => ({
  useActivitySession: () => ({ data: { planId: 3, planName: "Plan", status } }),
}));
vi.mock("./session-dialog", () => ({ SessionDialog: () => null }));

const { SessionCard } = await import("./session-card");
const { SessionDialog } = await import("./session-dialog");

it("opens the session, and closes it", () => {
  show(<SessionCard activityId={1} />);
  const dialog = () => element((e) => e.type === SessionDialog).props;
  expect(dialog()).toMatchObject({ open: false, status, planId: 3, date: "2026-12-24" });
  const open = element((e) => e.type === "button" && e.props.children === "Open session");
  (open.props.onClick as () => void)();
  show();
  expect(dialog().open).toBe(true);
  (dialog().onClose as () => void)();
  show();
  expect(dialog().open).toBe(false);
});
