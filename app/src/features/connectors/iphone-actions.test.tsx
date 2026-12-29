import type { ReactElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { IphoneStatus } from "@/bindings/IphoneStatus";

type Mutation = { mutationFn: (value?: unknown) => unknown; onSettled: () => unknown };
type Query = {
  queryKey: string[];
  refetchInterval: (query: { state: { data?: IphoneStatus } }) => number | false;
};

const seen = vi.hoisted(() => ({
  status: undefined as unknown,
  days: 0,
  mutations: [] as unknown[],
  queries: [] as unknown[],
  controls: [] as Record<string, (value?: unknown) => void>[],
  choices: [] as Record<string, (value?: unknown) => void>[],
  invoke: vi.fn(() => Promise.resolve()),
  invalidate: vi.fn(() => Promise.resolve()),
}));
vi.mock("@tauri-apps/api/core", () => ({ invoke: seen.invoke }));
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({ invalidateQueries: seen.invalidate }),
  useQuery: (options: Query) => {
    seen.queries.push(options);
    return {
      data:
        options.queryKey[0] === "iphone"
          ? seen.status
          : { days: seen.days, asOf: null, last: null },
    };
  },
  useMutation: (options: Mutation) => {
    seen.mutations.push(options);
    return { mutate: (value?: unknown) => options.mutationFn(value), isPending: false };
  },
}));
// Clicks need a browser; the handlers are called directly.
vi.mock("@/components/form-parts", () => ({
  FactCard: () => null,
  SwitchRow: (props: (typeof seen.controls)[number]) => {
    seen.controls.push(props);
    return null;
  },
}));
vi.mock("@/components/ui/button", () => ({
  Button: (props: (typeof seen.controls)[number]) => {
    seen.controls.push(props);
    return null;
  },
}));

// Always open here; the choices are called like buttons.
vi.mock("@/components/ui/alert-dialog", () => {
  const Part = ({ children }: { children?: unknown }) => children;
  const Choice = (props: (typeof seen.controls)[number]) => {
    seen.choices.push(props);
    return null;
  };
  return {
    AlertDialog: Part,
    AlertDialogAction: Choice,
    AlertDialogCancel: Part,
    AlertDialogContent: Part,
    AlertDialogDescription: Part,
    AlertDialogFooter: Part,
    AlertDialogHeader: Part,
    AlertDialogTitle: Part,
  };
});

const { IphonePanel } = await import("./iphone-panel");

const ON: IphoneStatus = {
  on: true,
  paired: null,
  connected: false,
  syncWanted: false,
  request: null,
  failure: null,
  lastError: null,
  syncing: null,
  lastResult: null,
};

function show(status: IphoneStatus): ReactElement {
  seen.status = status;
  const panel = <IphonePanel />;
  renderToStaticMarkup(panel);
  return panel;
}

beforeEach(() => {
  seen.mutations.length = seen.queries.length = seen.controls.length = 0;
  seen.choices.length = seen.days = 0;
  vi.clearAllMocks();
});

describe("the actions of the iPhone panel", () => {
  it("switches the connection on and off", () => {
    show(ON);
    seen.controls[0].onChange(false);
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_switch", { on: false });
    seen.controls[0].onChange(true);
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_switch", { on: true });
  });

  it("allows the connection to pair", () => {
    show({ ...ON, on: false });
    seen.controls[0].onClick();
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_switch", { on: true });
  });

  it("asks the iPhone for a sync, unless one is wanted or runs", () => {
    const paired = { name: "Test phone", pairedAt: 0, lastSync: null };
    show({ ...ON, paired });
    seen.controls[0].onClick();
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_request_sync");
    const syncing = { id: "a", phase: "goals", done: 0, total: 0, startedAt: 0 } as const;
    for (const more of [{ syncWanted: true }, { syncing }, { on: false }]) {
      seen.controls.length = 0;
      show({ ...ON, paired, ...more });
      expect(seen.controls[0].disabled).toBe(true);
    }
  });

  it("disconnects the paired iPhone", () => {
    show({ ...ON, paired: { name: "Test phone", pairedAt: 0, lastSync: null } });
    seen.controls[1].onClick();
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_disconnect", {
      deleteDailyValues: false,
    });
  });

  it("asks what becomes of the daily values the iPhone sent", () => {
    seen.days = 3;
    show({ ...ON, paired: { name: "Test phone", pairedAt: 0, lastSync: null } });
    seen.controls[1].onClick();
    expect(seen.invoke).not.toHaveBeenCalled();
    const [keep, remove] = seen.choices;
    keep.onClick();
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_disconnect", {
      deleteDailyValues: false,
    });
    remove.onClick();
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_disconnect", { deleteDailyValues: true });
  });

  it("sends the code for the request it belongs to", () => {
    const request = { id: "a", name: "x", checking: false, triesLeft: 3, wrongCode: false };
    show({ ...ON, request });
    void (seen.mutations.at(-1) as Mutation).mutationFn();
    expect(seen.invoke).toHaveBeenLastCalledWith("iphone_enter_code", { request: "a", code: "" });
  });

  it("looks at the status again after each action", () => {
    const request = { id: "a", name: "x", checking: false, triesLeft: 3, wrongCode: false };
    show({ ...ON, request });
    expect(seen.mutations).toHaveLength(4);
    for (const mutation of seen.mutations as Mutation[]) void mutation.onSettled();
    expect(seen.invalidate).toHaveBeenCalledTimes(4);
    expect(seen.invalidate).toHaveBeenCalledWith({ queryKey: ["iphone"] });
  });

  it("keeps looking while an iPhone may ask", () => {
    show(ON);
    const { refetchInterval } = seen.queries[0] as Query;
    expect(refetchInterval({ state: { data: ON } })).toBeGreaterThan(0);
    expect(refetchInterval({ state: { data: { ...ON, on: false } } })).toBe(false);
  });
});
