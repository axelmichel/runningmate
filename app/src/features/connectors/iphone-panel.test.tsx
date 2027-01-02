import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
import { formatDateTime } from "@/lib/format";

import { codeDigits, needsPolling } from "./iphone-code";
import { IphonePanel } from "./iphone-panel";

const OFF: IphoneStatus = {
  on: false,
  paired: null,
  connected: false,
  syncWanted: false,
  request: null,
  failure: null,
  lastError: null,
  syncing: null,
  lastResult: null,
};
const ON: IphoneStatus = { ...OFF, on: true };
const PAIRED = { name: "Test phone", pairedAt: 1_700_000_000, lastSync: null };
const REQUEST = { id: "a", name: "Test phone", checking: false, triesLeft: 3, wrongCode: false };

function panel(status: IphoneStatus, dailyValues?: DailyValuesInfo): string {
  const client = new QueryClient();
  client.setQueryData(["iphone"], status);
  client.setQueryData(["dailyValues"], dailyValues);
  return renderToStaticMarkup(
    <QueryClientProvider client={client}>
      <IphonePanel />
    </QueryClientProvider>,
  );
}

const SWITCHED_ON = 'aria-checked="true"';
const CODE_FIELD = 'id="iphone-code"';

describe("the iPhone panel", () => {
  it("asks for nothing while switched off", () => {
    const html = panel(OFF);
    expect(html).not.toContain(SWITCHED_ON);
    expect(html).not.toContain("Waiting for an iPhone");
    expect(html).not.toContain(CODE_FIELD);
    expect(html).not.toContain("Disconnect");
  });

  it("waits for an iPhone once switched on", () => {
    const html = panel(ON);
    expect(html).toContain(SWITCHED_ON);
    expect(html).toContain("Waiting for an iPhone");
    expect(html).not.toContain(CODE_FIELD);
  });

  it("asks for the code of the iPhone that wants to connect", () => {
    const html = panel({ ...ON, request: REQUEST });
    expect(html).toContain("“Test phone” wants to connect");
    expect(html).toContain(CODE_FIELD);
    expect(html).not.toContain("Wrong code");
    expect(html).not.toContain("Waiting for an iPhone");
  });

  it("says how many tries are left after a wrong code", () => {
    const wrong = { ...REQUEST, wrongCode: true };
    expect(panel({ ...ON, request: { ...wrong, triesLeft: 2 } })).toContain(
      "Wrong code. 2 tries left.",
    );
    expect(panel({ ...ON, request: { ...wrong, triesLeft: 1 } })).toContain(
      "Wrong code. 1 try left.",
    );
  });

  it("takes no other code while one is checked", () => {
    const html = panel({ ...ON, request: { ...REQUEST, wrongCode: true, checking: true } });
    expect(html).toContain("Checking the code…");
    expect(html).not.toContain("Wrong code");
    expect(html).toMatch(
      /<input[^>]*disabled=""[^>]*id="iphone-code"|id="iphone-code"[^>]*disabled=""/,
    );
  });

  it("says why a code no longer counts", () => {
    expect(panel({ ...ON, failure: "expired" })).toContain("The code has expired");
    expect(panel({ ...ON, failure: "tooManyTries" })).toContain("wrong too often");
  });

  it("shows the paired iPhone, reachable or not", () => {
    const on = panel({ ...ON, paired: PAIRED });
    expect(on).toContain("Test phone");
    expect(on).toContain("Paired since");
    expect(on).toContain("Disconnect");
    expect(on).not.toContain("Waiting for an iPhone");
    expect(on).not.toContain("not reachable");
    expect(panel({ ...OFF, paired: PAIRED })).toContain("not reachable while switched off");
  });

  it("says at which step the last sync failed, why and when", () => {
    expect(panel({ ...ON, paired: PAIRED })).not.toContain('role="alert"');
    const time = 1_790_000_000;
    const html = panel({
      ...ON,
      paired: PAIRED,
      lastError: { step: "goals", path: "GET /v1/goals", status: 500, message: "disk full", time },
    });
    expect(html).toContain("Sync failed at goals: disk full");
    expect(html).toContain(`${formatDateTime(time)} · GET /v1/goals · 500`);
  });

  it("shows how far the sync is, and then what came of it", () => {
    const syncing = { id: "a", phase: "activities", done: 12, total: 40, startedAt: 0 } as const;
    const html = panel({ ...ON, paired: PAIRED, syncing });
    expect(html).toContain("Syncing activities 12/40");
    expect(html).toContain("translateX(-70%)");
    expect(html).not.toContain("not synced yet");

    const lastResult = {
      id: "a",
      finishedAt: Math.floor(Date.now() / 1000),
      outcome: "complete",
      counts: { sent: 12, received: 3, deleted: 0, failed: 0 },
      dailyValues: "sent",
      days: 366,
    } as const;
    const after = panel({ ...ON, paired: PAIRED, lastResult });
    expect(after).toContain(
      "iPhone synced just now · 12 from the iPhone, 3 to the iPhone · daily values: 366 days",
    );
    expect(after).not.toContain('data-slot="progress"');
    expect(panel(ON)).not.toContain("not synced yet");
  });

  it("tells how many daily values are stored, as of when and up to which day", () => {
    const none = { days: 0, asOf: null, last: null, hasValues: false };
    const some = { days: 366, asOf: 1_790_000_000, last: "2026-09-21", hasValues: true };
    const block = "Daily values from the iPhone";
    const html = panel({ ...ON, paired: PAIRED }, some);
    expect(html).toContain(block);
    expect(html).toContain(`366 days, as of ${formatDateTime(some.asOf)}`);
    expect(html).toContain("Last day: Sep 21, 2026");
    const empty = panel({ ...ON, paired: PAIRED }, none);
    expect(empty).toContain("None stored.");
    expect(empty).not.toContain("Last day");
    // They stay after disconnecting.
    expect(panel(ON, some)).toContain(block);
    expect(panel(ON, none)).not.toContain(block);
  });

  it("looks again only while an iPhone may ask", () => {
    expect(needsPolling(undefined)).toBe(false);
    expect(needsPolling(OFF)).toBe(false);
    expect(needsPolling(ON)).toBe(true);
    expect(needsPolling({ ...ON, request: REQUEST })).toBe(true);
    expect(needsPolling({ ...ON, paired: PAIRED })).toBe(false);
  });

  it("takes the digits of a pasted code", () => {
    expect(codeDigits("482 913")).toBe("482913");
    expect(codeDigits("48-29a1")).toBe("48291");
    expect(codeDigits("48291377")).toBe("482913");
  });

  it("pairs one from the start, by allowing the connection", () => {
    expect(panel(OFF)).toMatch(/<button[^>]*>(Pair)</);
    expect(panel(ON)).not.toMatch(/<button[^>]*>(Pair)</);
  });

  it("tells being paired from being connected", () => {
    const away = panel({ ...ON, paired: PAIRED });
    expect(away).toMatch(/<button(?![^>]*disabled="")[^>]*>(Sync now)</);
    expect(away).toContain("not connected: RunningMate isn&#x27;t open on the iPhone");
    expect(panel({ ...ON, paired: PAIRED, connected: true })).toContain("connected right now");
    const waiting = panel({ ...ON, paired: PAIRED, syncWanted: true });
    expect(waiting).toContain("Waiting for the iPhone…");
    expect(waiting).toContain("open RunningMate on the iPhone, then the sync begins");
    expect(panel(ON)).not.toContain("Sync now<");
  });

  it("tells what is synced in which direction", () => {
    const html = panel(ON).replace(/<[^>]*>+/g, "|");
    for (const fact of [
      "Activities||in both directions",
      "Daily values||from the iPhone",
      "Details and zones||in both directions",
      "Segments||to the iPhone",
    ])
      expect(html).toContain(fact);
  });

  it("draws the connection only while there is one", () => {
    const pale = (status: IphoneStatus) => panel(status).includes("w-[148px] shrink-0 opacity-30");
    expect([pale(OFF), pale(ON), pale({ ...OFF, paired: PAIRED })]).toEqual([true, true, true]);
    // Paired is not yet connected.
    expect(pale({ ...ON, paired: PAIRED })).toBe(true);
    expect(pale({ ...ON, paired: PAIRED, connected: true })).toBe(false);
  });
});
