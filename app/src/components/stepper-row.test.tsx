import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { setLanguage } from "@/i18n";
import { close, element, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);

const { numberFormat, TIME_FORMAT } = await import("./stepper-format");
const { StepperRow } = await import("./stepper-row");

describe("a value of a stepper", () => {
  afterEach(() => setLanguage("en"));

  it("is written and typed with the decimals it has", () => {
    const { shown, typed, parse, allowed } = numberFormat(4);
    expect([5, 21.0975, 10000].map(shown)).toEqual(["5", "21.0975", "10,000"]);
    expect([5, 21.0975, 10000].map(typed)).toEqual(["5", "21.0975", "10000"]);
    setLanguage("de");
    expect([shown(21.0975), typed(7.5)]).toEqual(["21,0975", "7,5"]);
    expect(["7,5", "7.5", "", ","].map(parse)).toEqual([7.5, 7.5, null, null]);
    expect(["7,", "7.0975", "7.09751", "-1", "x"].map((text) => allowed.test(text))).toEqual([
      true,
      true,
      false,
      false,
      false,
    ]);
    expect(numberFormat().allowed.test("7.")).toBe(false);
  });

  it.each([
    ["45", 45 * 60],
    ["50:00", 3000],
    ["1:45:30", 6330],
    ["", 0],
  ])("is a time: %s", (text, seconds) => {
    expect(TIME_FORMAT.allowed.test(text)).toBe(true);
    expect(TIME_FORMAT.parse(text)).toBe(seconds);
  });
});

describe("a stepper", () => {
  const onChange = vi.fn();
  const row = (value: number | null, limits: object = {}) => {
    close();
    onChange.mockClear();
    show(
      <StepperRow
        name="Weeks"
        value={value}
        step={5}
        format={numberFormat()}
        onChange={onChange}
        {...limits}
      />,
    );
  };
  const button = (label: string) => element((e) => e.props["aria-label"] === label).props;
  const press = (label: string) => {
    (button(label).onClick as () => void)();
    return onChange.mock.lastCall![0];
  };
  const [less, more] = ["Decrease: Weeks", "Increase: Weeks"];
  beforeEach(() => close());

  it("goes up and down, to no value without a least one", () => {
    row(10);
    expect([press(more), press(less)]).toEqual([15, 5]);
    row(5);
    expect(press(less)).toBeNull();
  });

  it("begins with a step, or with the first value", () => {
    row(null);
    expect(button(less).disabled).toBe(true);
    expect(press(more)).toBe(5);
    row(null, { first: 360 });
    expect(press(more)).toBe(360);
  });

  it("ends at its limits", () => {
    const off = (value: number) => {
      row(value, { least: 1, most: 24 });
      return [button(less).disabled, button(more).disabled];
    };
    expect([off(1), off(2), off(24)]).toEqual([
      [true, false],
      [false, false],
      [false, true],
    ]);
  });

  it("takes what is typed, and leaves it as it is until the field is left", () => {
    const field = () => element((e) => e.type === "input").props;
    const type = (value: string) => {
      (field().onChange as (event: object) => void)({ target: { value } });
      show();
    };
    row(10);
    (field().onFocus as () => void)();
    show();
    type("");
    expect([field().value, onChange.mock.lastCall]).toEqual(["", [null]]);
    type("012");
    expect([field().value, onChange.mock.lastCall]).toEqual(["012", [12]]);
    type("12x");
    expect([field().value, onChange.mock.calls.length]).toEqual(["012", 2]);
    (field().onBlur as () => void)();
    show();
    expect(field().value).toBe("10");
  });
});
