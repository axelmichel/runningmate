import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { close, element, elements, openWindow, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
const backend = vi.hoisted(() => ({ gallery: [] as unknown[] }));
vi.mock("@tanstack/react-query", () => ({ useQuery: () => ({ data: backend.gallery }) }));
vi.mock("@tauri-apps/api/core", () => ({ convertFileSrc: (path: string) => path }));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 29) }));
vi.mock("@/features/detail/activity-page", () => ({ ActivityPage: () => null }));

const { MediaLightbox } = await import("@/components/media-lightbox");
const { HeadButton } = await import("@/components/page-head");
const { Button } = await import("@/components/ui/button");
const { HeadSlotContext } = await import("@/components/head-slot");
const { GalleryPage } = await import("./gallery-page");

const item = (id: number, mediaType = "image", activityId = 1) => ({
  activityId,
  activityTitle: "Tour",
  activityDate: new Date(2026, 11, 23, 12).getTime() / 1000,
  viewMode: "Cycling",
  media: { id, mediaType, filePath: `${id}.jpg`, linked: false, missing: false },
});

beforeEach(() => close());
afterEach(() => void vi.unstubAllGlobals());

describe("the groups of the gallery", () => {
  it.each([
    [["image"], "1 photo"],
    [["image", "image"], "2 photos"],
    [["video"], "1 video"],
    [["video", "video"], "2 videos"],
    [["image", "video"], "2 photos and videos"],
  ])("name what is among %o", (types, text) => {
    openWindow(1440, { "runningmate-gallery-layout": "activities" });
    backend.gallery = types.map((type, i) => item(i + 1, type));
    expect(show(<GalleryPage />)).toContain(`Wed, Dec 23 · ${text}</span>`);
  });
});

describe("the slideshow", () => {
  const start = () => element((e) => e.type === HeadButton).props;
  const lightbox = () => element((e) => e.type === MediaLightbox).props;
  const press = (onClick: unknown) => {
    (onClick as () => void)();
    show();
  };

  it.each([
    [0, true],
    [1, true],
    [2, false],
  ])("with %i to show is off: %s", (count, isOff) => {
    openWindow(1440);
    backend.gallery = Array.from({ length: count }, (_, i) => item(i + 1));
    show(<GalleryPage />);
    expect(start().disabled).toBe(isOff);
  });

  it("has its button in the head of the page", () => {
    openWindow(1440);
    backend.gallery = [];
    const html = show(
      <HeadSlotContext value={null}>
        <GalleryPage />
      </HeadSlotContext>,
    );
    // Not where the page is, while the head isn't there yet.
    expect(html).not.toContain("Slideshow");
  });

  it("starts at the first and runs, a tile only opens", () => {
    openWindow(1440);
    backend.gallery = [item(1), item(2)];
    show(<GalleryPage />);
    press(start().onClick);
    expect(lightbox()).toMatchObject({ index: 0, startsPlaying: true });
    const playing = () =>
      elements((e) => e.type === Button && [e.props.children].flat().includes("Pause")).length;
    expect(playing()).toBe(1);

    press(() => (lightbox().onIndexChange as (index: null) => void)(null));
    press(elements((e) => e.type === "button" && !!e.props.title)[1].props.onClick);
    expect(playing()).toBe(0);
    expect(element((e) => e.type === MediaLightbox).props.startsPlaying).toBe(false);
  });
});
