import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

type Mutation = { mutationFn: () => unknown; onSettled: () => unknown };
type Props = { onClick: () => void; disabled?: boolean };

const seen = vi.hoisted(() => ({
  info: { days: 0, asOf: null as number | null },
  buttons: [] as unknown[],
  choices: [] as unknown[],
  invoke: vi.fn(() => Promise.resolve()),
  invalidate: vi.fn(() => Promise.resolve()),
}));
vi.mock("@tauri-apps/api/core", () => ({ invoke: seen.invoke }));
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({ invalidateQueries: seen.invalidate }),
  useQuery: () => ({ data: seen.info }),
  useMutation: (options: Mutation) => ({
    mutate: () => {
      void options.mutationFn();
      void options.onSettled();
    },
    isPending: false,
  }),
}));
// Clicks need a browser; the handlers are called directly.
vi.mock("@/components/ui/button", () => ({
  Button: (props: Props) => {
    seen.buttons.push(props);
    return null;
  },
}));
vi.mock("@/components/ui/alert-dialog", () => {
  const Part = ({ children }: { children?: unknown }) => children;
  return {
    AlertDialog: Part,
    AlertDialogAction: (props: Props) => {
      seen.choices.push(props);
      return null;
    },
    AlertDialogCancel: Part,
    AlertDialogContent: Part,
    AlertDialogDescription: Part,
    AlertDialogFooter: Part,
    AlertDialogHeader: Part,
    AlertDialogTitle: Part,
  };
});

const { DailyValues } = await import("./daily-values");

beforeEach(() => {
  seen.buttons.length = seen.choices.length = 0;
  vi.clearAllMocks();
});

describe("the daily values in the settings", () => {
  it("are deleted after a question", () => {
    seen.info = { days: 1234, asOf: 1_700_000_000 };
    expect(renderToStaticMarkup(<DailyValues />)).toContain("1,234 days, as of ");
    const button = seen.buttons[0] as Props;
    expect(button.disabled).toBe(false);
    button.onClick();
    expect(seen.invoke).not.toHaveBeenCalled();
    (seen.choices[0] as Props).onClick();
    expect(seen.invoke).toHaveBeenCalledWith("delete_daily_values");
    expect(seen.invalidate).toHaveBeenCalledWith({ queryKey: ["dailyValues"] });
  });

  it("say how to get some, with nothing to delete", () => {
    seen.info = { days: 0, asOf: null };
    expect(renderToStaticMarkup(<DailyValues />)).toContain("None stored.");
    expect((seen.buttons[0] as Props).disabled).toBe(true);
  });
});
