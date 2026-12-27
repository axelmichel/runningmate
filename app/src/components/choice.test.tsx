import { expect, it, vi } from "vitest";

import { element, elements, show } from "@/test/app-window";

vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);

const { Choices, Switch } = await import("./choice");

it.each([
  ["switch", Switch],
  ["choice buttons", Choices],
])("a %s tells which one is pressed and what was clicked", (_, Kind) => {
  const onChange = vi.fn();
  const options = ["day", "week", "month"].map((value) => ({ value, label: value }));
  show(<Kind label="View" options={options} value="week" onChange={onChange} />);
  expect(element((e) => e.props.role === "group").props["aria-label"]).toBe("View");
  const buttons = elements((e) => e.type === "button");
  expect(buttons.map((b) => b.props["aria-pressed"])).toEqual([false, true, false]);
  (buttons[2].props.onClick as () => void)();
  expect(onChange).toHaveBeenCalledExactlyOnceWith("month");
});

it("a placeholder does nothing, and says so", () => {
  const options = [
    { value: "month", label: "Month" },
    { value: "year", label: "Year", isPlaceholder: true },
  ];
  show(<Switch label="View" options={options} value="month" onChange={vi.fn()} />);
  const [month, year] = elements((e) => e.type === "button").map(({ props }) => props);
  expect(year["aria-disabled"]).toBe(true);
  expect(year.onClick).toBeUndefined();
  expect(month["aria-disabled"]).toBeUndefined();
});
