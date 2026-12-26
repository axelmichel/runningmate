import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type { User } from "@/bindings/User";

import { ZonesFormView } from "./zones-form";

const EMPTY: User = {
  id: 1,
  name: null,
  weight: null,
  height: null,
  birthday: null,
  age: null,
  hrMin: null,
  hrMax: null,
  vo2max: null,
  gender: null,
  zoneMethod: "custom",
  customZones: null,
  zones: null,
};

function form(user: User): string {
  return renderToStaticMarkup(
    <QueryClientProvider client={new QueryClient()}>
      <ZonesFormView user={user} />
    </QueryClientProvider>,
  );
}

describe("the zones form", () => {
  it("says what the suggested bounds come from", () => {
    const known = "from your maximum heart rate or age";
    const assumed = "a maximum heart rate of 180 bpm";
    expect(form(EMPTY)).toContain(assumed);
    for (const detail of [{ hrMax: 185 }, { birthday: "29.02.1980", age: 46 }, { age: 46 }]) {
      const html = form({ ...EMPTY, ...detail });
      expect(html).toContain(known);
      expect(html).not.toContain(assumed);
    }
    const saved = form({ ...EMPTY, customZones: [110, 130, 150, 165, 185] });
    expect(saved).not.toContain("Suggested");
  });
});
