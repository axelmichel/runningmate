import type { ActivityDetail } from "@/bindings/ActivityDetail";
import { PageColumns } from "@/components/page";

import { CourseCard } from "./course-card";
import { EffectCard } from "./effect-card";
import { FitnessTrendCard, HeartRateTrendCard } from "./trend-cards";
import { ZonesCard } from "./zones-card";

/** The curves of the activity, what they did for the training, and where it stands in the last weeks. */
export function AnalysisTab({ activity }: { activity: ActivityDetail }) {
  const { id, viewMode } = activity;
  return (
    <PageColumns
      first={<CourseCard activityId={id} view={viewMode} />}
      second={
        <>
          <ZonesCard activity={activity} />
          <EffectCard activityId={id} />
        </>
      }
      third={
        <>
          <FitnessTrendCard activityId={id} />
          <HeartRateTrendCard activityId={id} />
        </>
      }
    />
  );
}
