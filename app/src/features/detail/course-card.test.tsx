import { beforeEach, describe, expect, it, vi } from "vitest";

import type { TrackPoint } from "@/bindings/TrackPoint";
import { close, element, elements, show } from "@/test/app-window";

const answers = vi.hoisted(() => ({}) as Record<string, unknown>);
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", () => ({
  useQuery: ({ queryKey }: { queryKey: string[] }) => ({ data: answers[queryKey[0]] }),
}));

const { CourseCard } = await import("./course-card");
const { Curve } = await import("./curve");

const points = [118, 140, 156, 168, 160].map((heartRate, i) => ({
  heartRate,
  elevation: 10 * (i + 1),
  distance: i,
  elapsed: i * 330,
  pace: null,
  gap: null,
  cadence: null,
  power: null,
})) as TrackPoint[];

beforeEach(() => {
  close();
  answers.series = points;
  answers.zones = [111, 129, 148, 166, 185].map((maxBpm) => ({ maxBpm }));
});

const text = (html: string) => html.replace(/<[^>]*>/g, "|").replace(/[|\s]*\|[|\s]*/g, "|");
const line = () => element((e) => e.type === "input").props;
const moveTo = (value: number) => {
  (line().onChange as (event: object) => void)({ target: { value: String(value) } });
  return text(show());
};

describe("the line over the curves", () => {
  it("tells the values where it is moved to, and that place", () => {
    show(<CourseCard activityId={1} view="Running" />);
    expect(line()["aria-valuetext"]).toBe("km 2.0 after 11:00");
    const start = moveTo(0);
    expect(start).toContain("|km 0.0|after 0:00|");
    expect(start).toContain("|10|m|");
    expect(start).toContain("|118|bpm|");
    const end = moveTo(500);
    expect(end).toContain("|km 4.0|after 22:00|");
    expect(end).toContain("|160|bpm|");
    // Between two points it is at the nearer one, in every curve.
    expect(moveTo(320)).toContain("|km 3.0|after 16:30|");
    const places = elements((e) => (e.props.style as { left?: string })?.left === "75%");
    // Two curves, the thumb, and the mark of kilometre 3.
    expect(places).toHaveLength(4);
  });

  it("goes over a pace with the fast at the top, and as it is when it hardly changes", () => {
    answers.series = points.map((point) => ({ ...point, pace: 5.5, gap: 5.4 }));
    show(<CourseCard activityId={1} view="Running" />);
    const curves = () => elements((e) => e.type === Curve).map((e) => e.props);
    expect(curves().map((e) => e.isReversed ?? false)).toEqual([false, false, true]);
    const { min, max } = curves()[2].range as { min: number; max: number };
    expect(max - min).toBeCloseTo(1);
    // A higher heart rate is higher up, a slower pace lower down.
    answers.series = points.map((point, i) => ({ ...point, pace: 5 + i }));
    const paths = [...show().matchAll(/<path d="M0\.0 ([\d.]+)[^"]*L1000\.0 ([\d.]+)"/g)];
    const [heartRate, pace] = paths
      .slice(-2)
      .map(([, first, last]) => Number(last) - Number(first));
    expect(heartRate).toBeLessThan(0);
    expect(pace).toBeGreaterThan(0);
  });

  it("goes over the speed of a ride, which has none while standing", () => {
    answers.series = points.map((point, i) => ({ ...point, pace: i === 2 ? 0 : 3 }));
    expect(text(show(<CourseCard activityId={1} view="Cycling" />))).toContain(
      "|Speed|20–20 km/h|",
    );
  });

  it("goes over a heart rate in the colours of its zones", () => {
    show(<CourseCard activityId={1} view="Running" />);
    const curves = () => elements((e) => e.type === Curve).map((e) => e.props.zoneBounds);
    expect(curves()).toEqual([undefined, [111, 129, 148, 166, 185]]);
    expect(show()).toMatch(/stroke:url\(#.+\)/);
    answers.zones = null;
    expect(show()).not.toContain("linearGradient");
  });
});
