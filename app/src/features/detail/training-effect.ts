import type { TrainingEffect } from "@/bindings/TrainingEffect";
import { t, tk } from "@/i18n";
import { formatNumber } from "@/lib/format";

/** The usual wording of a training effect 0–5, one per whole step (5 is overreaching). */
const LABELS = [
  tk("No effect"),
  tk("Minor"),
  tk("Maintaining"),
  tk("Improving"),
  tk("Highly improving"),
  tk("Overreaching"),
] as const;

/** Whole step 0–5 of a training effect, after rounding to one decimal as it is shown. */
export function effectLevel(value: number): number {
  return Math.min(5, Math.max(0, Math.floor(Math.round(value * 10) / 10)));
}

export function effectLabel(value: number): string {
  return t(LABELS[effectLevel(value)]);
}

/** Wording for the effect score (1–12). */
const DESCRIPTIONS: Record<number, string> = {
  1: tk("Recovery – minimal training stimulus, good for recovery."),
  2: tk("Recovery – very light effort, maintains fitness but doesn’t improve it."),
  3: tk("Base – light training, improves basic endurance."),
  4: tk("Base – moderate training, beneficial for building endurance."),
  5: tk("Base – strong endurance training, prepares for harder sessions."),
  6: tk("Tempo – improves aerobic capacity and sustainable speed."),
  7: tk("Tempo – effective for increasing endurance performance."),
  8: tk("Threshold – high-intensity effort, enhances lactate threshold."),
  9: tk("Threshold – very strong training effect, challenging but sustainable."),
  10: tk("VO2 Max – near-maximal effort, improves oxygen utilization."),
  11: tk("VO2 Max – very high intensity, excellent for performance gains."),
  12: tk("Anaerobic – extreme effort, boosts speed and explosive power."),
};

export function effectDescription(score: number): string {
  return t(DESCRIPTIONS[score] ?? tk("Unknown training effect."));
}

/** "3 days" above 24 hours, otherwise whole hours. */
export function formatRecovery(hours: number): string {
  if (hours > 24) {
    const days = Math.floor(hours / 24);
    return t("{{count}} day", { count: days });
  }
  const whole = Math.floor(hours);
  return t("{{count}} hour", { count: whole });
}

/** Where the heart rates and the fitness level come from, mentioning every fallback. */
export function basisNotes(effect: TrainingEffect): string[] {
  const max = { bpm: effect.maxHeartRate };
  const rest = { bpm: effect.restingHeartRate };
  const notes = [
    {
      entered: t("Maximum heart rate {{bpm}} bpm, as you entered it.", max),
      ageAndSex: t("Maximum heart rate {{bpm}} bpm: estimated from your age and sex.", max),
      fallback: t(
        "Maximum heart rate {{bpm}} bpm assumed: enter it, or your birthday and sex.",
        max,
      ),
    }[effect.maxHeartRateSource],
    effect.restingHeartRateSource === "appleHealth"
      ? t("Resting heart rate {{bpm}} bpm from Apple Health.", rest)
      : t("Resting heart rate {{bpm}} bpm assumed: no usable one from Apple Health.", rest),
  ];
  const vo2max = { value: formatNumber(effect.vo2max, 1) };
  notes.push(
    effect.vo2maxSource
      ? {
          measured: t(
            "Rated for your VO2max of {{value}}, the mean of Apple Health & Garmin.",
            vo2max,
          ),
          appleHealth: t("Rated for your VO2max of {{value}} from Apple Health.", vo2max),
          garmin: t("Rated for your VO2max of {{value}} from Garmin.", vo2max),
          heartRate: t("Rated for your VO2max of {{value}}, estimated from heart rate.", vo2max),
          profile: t("Rated for your VO2max of {{value}} from your profile.", vo2max),
        }[effect.vo2maxSource]
      : t(
          "Rated for an average fitness level: no recent VO2max measured or estimated, and none in your profile.",
        ),
  );
  if (effect.fromSplits) {
    notes.push(t("Calculated from the split averages: the activity has no recorded track."));
  }
  return notes;
}
