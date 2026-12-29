import { describe, expect, it } from "vitest";

import type { TrainingEffect } from "@/bindings/TrainingEffect";

import { COLOR_STEPS, robustRange, runsOf, scaleOf, stepColor, stepOf } from "./color-scale";
import {
  basisNotes,
  effectDescription,
  effectLabel,
  effectLevel,
  formatRecovery,
} from "./training-effect";

describe("colour scale", () => {
  it("mixes the colours of the zones and ends in the first and last", () => {
    expect(stepColor(0)).toContain("var(--zone-1) 100%");
    expect(stepColor(COLOR_STEPS - 1)).toContain("0%, var(--zone-5)");
    expect(stepColor(4)).toBe("color-mix(in srgb, var(--zone-2) 55%, var(--zone-3))");
    expect(stepColor(null)).toBe("var(--curve-behind)");
  });

  it("has a step for each value, those beyond the scale at its ends", () => {
    const scale = scaleOf(Array.from({ length: 101 }, (_, i) => i))!;
    expect(scale).toEqual({ low: 5, high: 95 });
    expect([-3, 5, 50, 95, 200].map((value) => stepOf(scale, value))).toEqual([0, 0, 6, 11, 11]);
    expect(stepOf(scale, null)).toBeNull();
  });

  it("goes from the slowest pace to the fastest", () => {
    const scale = scaleOf([4, null, 5, 6], true)!;
    expect(scale).toEqual({ low: 6, high: 4 });
    expect([6, 5, 4].map((pace) => stepOf(scale, pace))).toEqual([0, 6, 11]);
  });

  it("is in the middle where all is the same, and nowhere without values", () => {
    expect(stepOf(scaleOf([140])!, 140)).toBe(6);
    expect(scaleOf([null, null])).toBeNull();
    expect(scaleOf([])).toBeNull();
  });

  it("cuts the way where the colour changes, without gaps", () => {
    expect(runsOf([9, 1, 1, null, 2])).toEqual([
      { from: 0, to: 2, step: 1 },
      { from: 2, to: 3, step: null },
      { from: 3, to: 4, step: 2 },
    ]);
    expect(runsOf([1])).toEqual([]);
  });

  it("ignores outliers for the range", () => {
    const values = [...Array.from({ length: 98 }, (_, i) => 5 + i / 100), 1, 99];
    const [low, high] = robustRange(values);
    expect(low).toBeGreaterThan(4.9);
    expect(high).toBeLessThan(6);
    expect(robustRange([3, 3])).toEqual([2, 4]);
  });
});

describe("training effect wording", () => {
  it("labels the 0–5 scale and the recovery", () => {
    expect(effectLevel(0)).toBe(0);
    expect(effectLevel(0.96)).toBe(1);
    expect(effectLevel(2.9)).toBe(2);
    expect(effectLevel(3)).toBe(3);
    expect(effectLevel(7)).toBe(5);
    expect(effectLabel(0.4)).toBe("No effect");
    expect(effectLabel(3.4)).toBe("Improving");
    expect(effectLabel(4.9)).toBe("Highly improving");
    expect(effectLabel(5)).toBe("Overreaching");
    expect(formatRecovery(8.03)).toBe("8 hours");
    expect(formatRecovery(55)).toBe("2 days");
  });

  it("names every fallback for the heart rates and the fitness level", () => {
    const effect: TrainingEffect = {
      aerobic: 2.5,
      anaerobic: 0,
      peakEpoc: 22,
      recoveryHours: 17,
      maxHeartRate: 170,
      maxHeartRateSource: "ageAndSex",
      restingHeartRate: 60,
      restingHeartRateSource: "default",
      vo2max: null,
      vo2maxSource: null,
      fromSplits: true,
    };
    const notes = basisNotes(effect);
    expect(notes[0]).toContain("your age and sex");
    expect(notes[1]).toContain("assumed");
    expect(notes[2]).toContain("average fitness");
    expect(notes).toHaveLength(4);
    const fallback = basisNotes({ ...effect, maxHeartRateSource: "fallback" });
    expect(fallback[0]).toContain("assumed");
    expect(
      basisNotes({
        ...effect,
        maxHeartRateSource: "entered",
        restingHeartRateSource: "appleHealth",
        vo2max: 48.2,
        vo2maxSource: "heartRate",
        fromSplits: false,
      }),
    ).toEqual([
      "Maximum heart rate 170 bpm, as you entered it.",
      "Resting heart rate 60 bpm from Apple Health.",
      "Rated for your VO2max of 48.2, estimated from heart rate.",
    ]);
    const sources = {
      measured: "Rated for your VO2max of 48.2, the mean of Apple Health & Garmin.",
      appleHealth: "Rated for your VO2max of 48.2 from Apple Health.",
      garmin: "Rated for your VO2max of 48.2 from Garmin.",
      profile: "Rated for your VO2max of 48.2 from your profile.",
    } as const;
    for (const source of ["measured", "appleHealth", "garmin", "profile"] as const) {
      const rated = basisNotes({ ...effect, vo2max: 48.2, vo2maxSource: source });
      expect(rated[2]).toBe(sources[source]);
    }
  });
});

describe("effect score wording", () => {
  it("describes each score", () => {
    expect(effectDescription(1)).toMatch(/^Recovery/);
    expect(effectDescription(6)).toMatch(/^Tempo/);
    expect(effectDescription(12)).toMatch(/^Anaerobic/);
  });
});
