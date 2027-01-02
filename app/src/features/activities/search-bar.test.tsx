import { afterEach, beforeEach, expect, it, vi } from "vitest";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import { close, element, elements, show } from "@/test/app-window";

const field = vi.hoisted(() => ({ focus: vi.fn(), select: vi.fn() }));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
  useRef: () => ({ current: field }),
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("./filter-dialog", () => ({ FilterDialog: () => null }));

const { Button } = await import("@/components/ui/button");
const { Input } = await import("@/components/ui/input");
const { SearchBar } = await import("./search-bar");

let filter: ActivityFilter = {};
let isSearching = false;
/** With what the app keeps for it. */
function Bar() {
  return (
    <SearchBar
      view="All"
      filter={filter}
      today="2026-12-24"
      onFilterChange={(next) => (filter = next)}
      isSearching={isSearching}
      onSearched={() => (isSearching = false)}
      details={{ open: false, floats: false, setOpen: () => {} }}
    />
  );
}
const input = () => element((e) => e.type === Input).props;
const type = (value: string) => {
  (input().onChange as (event: object) => void)({ target: { value } });
  show();
};
const click = (label: string) => {
  const found = element((e) => e.type === "button" && e.props.title === label);
  (found.props.onClick as () => void)();
  show();
};
/** Until the pause after typing is over. */
const wait = () => {
  vi.runAllTimers();
  show();
};

beforeEach(() => {
  vi.useFakeTimers();
  vi.clearAllMocks();
  close();
  filter = {};
  isSearching = false;
});
afterEach(() => vi.useRealTimers());

it("puts the cursor into the field when it is searched, each time", () => {
  show(<Bar />);
  expect(field.focus).not.toHaveBeenCalled();
  for (const times of [1, 2]) {
    isSearching = true;
    show();
    expect(field.focus).toHaveBeenCalledTimes(times);
    expect(field.select).toHaveBeenCalledTimes(times);
    expect(isSearching).toBe(false);
    show();
  }
});

it("searches after a pause, beside the rest of the filter", () => {
  filter = { minDistance: 5 };
  show(<Bar />);
  type(" park ");
  expect(filter).toEqual({ minDistance: 5 });
  wait();
  expect(filter).toEqual({ minDistance: 5, searchText: "park" });
});

it("keeps what is searched for, until it is cleared", () => {
  for (const clear of [
    () => click("Clear search"),
    () => (input().onKeyDown as (event: object) => void)({ key: "Escape" }),
  ]) {
    close();
    filter = { searchText: "park" };
    show(<Bar />);
    expect(input().value).toBe("park");
    clear();
    show();
    wait();
    expect(filter.searchText).toBeUndefined();
    expect(elements((e) => e.props.title === "Clear search")).toEqual([]);
  }
});

it("takes out one part of the filter, or all with the search", () => {
  filter = { searchText: "park", minDistance: 5, minElevation: 100 };
  show(<Bar />);
  // The search is in the field, not named again.
  expect(show()).not.toContain("Search: park");
  const reset = () => elements((e) => e.type === Button && e.props.children === "Reset");
  (reset()[0].props.onClick as () => void)();
  show();
  expect(input().value).toBe("");
  wait();
  expect(filter).toEqual({});
  filter = { minDistance: 5 };
  show();
  expect(reset()).toEqual([]);
  click("Remove this filter");
  expect(filter).toEqual({});
});
