import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type { IphoneStatus } from "@/bindings/IphoneStatus";
import { formatDateTime } from "@/lib/format";

import { codeDigits, needsPolling } from "./iphone-code";
import { IphonePanel } from "./iphone-panel";

const OFF: IphoneStatus = {
  on: false,
  paired: null,
  request: null,
  failure: null,
  lastError: null,
};
const ON: IphoneStatus = { ...OFF, on: true };
const PAIRED = { name: "Test phone", pairedAt: 1_700_000_000, lastSync: null };
const REQUEST = { id: "a", name: "Test phone", checking: false, triesLeft: 3, wrongCode: false };

function panel(status: IphoneStatus): string {
  const client = new QueryClient();
  client.setQueryData(["iphone"], status);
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
});
