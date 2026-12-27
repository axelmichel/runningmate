import type { ReactNode } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { vi } from "vitest";

// Without a browser nothing keeps state, runs effects or takes clicks between two renders. The
// parts here stand in for that: hooks with one slot per call in render order, every element with
// its props, and a window that takes events. A test mocks `react` with `hooks` and
// `react/jsx-dev-runtime` with `record`. The hooks called must not change between two renders.

type Slot = { value?: unknown; deps?: unknown[]; cleanUp?: () => void };
type Update = unknown | ((current: unknown) => unknown);
type Props = Record<string, unknown> & { children?: ReactNode };
export type Seen = { type: unknown; props: Props; key?: string };

const slots: Slot[] = [];
let next = 0;
let dirty = false;
let effects: (() => void)[] = [];
let seen: Seen[] = [];
let shown: ReactNode = null;
let html = "";

const slot = () => (slots[next++] ??= {});
const resolve = (value: Update, current?: unknown) =>
  typeof value === "function" ? value(current) : value;

export const hooks = {
  useState(initial: Update) {
    const own = slot();
    if (!("value" in own)) own.value = resolve(initial);
    const set = (value: Update) => {
      const changed = resolve(value, own.value);
      if (Object.is(own.value, changed)) return;
      own.value = changed;
      dirty = true;
    };
    return [own.value, set];
  },
  /** Of elements it stays empty: nothing is attached without a browser. */
  useRef(initial: unknown) {
    const own = slot();
    own.value ??= { current: initial };
    return own.value;
  },
  useEffect(effect: () => void | (() => void), deps?: unknown[]) {
    const own = slot();
    if (deps && own.deps?.every((dep, i) => Object.is(dep, deps[i]))) return;
    own.deps = deps;
    effects.push(() => {
      own.cleanUp?.();
      own.cleanUp = effect() ?? undefined;
    });
  },
  /** Always runs the callback of the last render. */
  useEffectEvent(callback: (...args: unknown[]) => unknown) {
    const own = slot();
    own.value = callback;
    return (...args: unknown[]) => (own.value as typeof callback)(...args);
  },
  useSyncExternalStore(subscribe: (changed: () => void) => () => void, snapshot: () => unknown) {
    const own = slot();
    own.cleanUp ??= subscribe(() => (dirty = true));
    return snapshot();
  },
};

/** The JSX runtime `actual`, noting every element it makes. */
export function record<T extends { jsxDEV: unknown }>(actual: T): T {
  const jsxDEV = actual.jsxDEV as (type: unknown, props: Props, ...rest: unknown[]) => unknown;
  return {
    ...actual,
    jsxDEV: (type: unknown, props: Props, key?: string, ...rest: unknown[]) => {
      seen.push({ type, props, key });
      return jsxDEV(type, props, key, ...rest);
    },
  };
}

/** Renders until the state has settled, and returns what is shown. */
export function show(what: ReactNode = shown): string {
  shown = what;
  do {
    dirty = false;
    next = 0;
    effects = [];
    seen = [];
    html = renderToStaticMarkup(what);
    effects.forEach((run) => run());
  } while (dirty);
  return html;
}

/** Renders again if the state has changed. */
const settle = () => (dirty ? show() : html);

/**
 * Forgets the state and takes back the effects; with `kept` only after that many hooks, for a part
 * that gives way to another one.
 */
export function close(kept = 0) {
  slots.splice(kept).forEach(({ cleanUp }) => cleanUp?.());
}

/** The elements of the last render that `matches` accepts. */
export const elements = (matches: (element: Seen) => unknown) => seen.filter(matches);

/** The only element of the last render that `matches` accepts. */
export function element(matches: (element: Seen) => unknown): Seen {
  const found = elements(matches);
  if (found.length !== 1) throw new Error(`${found.length} elements instead of one`);
  return found[0];
}

/** A window of this width as the global one, with storage. */
export function openWindow(width: number, stored: Record<string, string> = {}) {
  const storage = new Map(Object.entries(stored));
  const fake = Object.assign(new EventTarget(), {
    innerWidth: width,
    matchMedia: () => new EventTarget(),
  });
  vi.stubGlobal("window", fake);
  vi.stubGlobal("document", {});
  vi.stubGlobal("localStorage", {
    getItem: (key: string) => storage.get(key) ?? null,
    setItem: (key: string, value: string) => storage.set(key, value),
  });
  return {
    storage,
    resize(to: number) {
      fake.innerWidth = to;
      fake.dispatchEvent(new Event("resize"));
      return settle();
    },
    press(key: string, held: { metaKey?: boolean } = {}) {
      fake.dispatchEvent(Object.assign(new Event("keydown"), { key, ...held }));
      return settle();
    },
  };
}
