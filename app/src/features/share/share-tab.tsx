import { useQuery } from "@tanstack/react-query";
import { open, save } from "@tauri-apps/plugin-dialog";
import { Loader2 } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";
import { toast } from "sonner";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import { Button } from "@/components/ui/button";
import { useSeries } from "@/features/detail/use-series";
import { useColumns } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { ImagePanel } from "./image-panel";
import { SelectionPanel } from "./selection-panel";
import {
  align,
  applyMoves,
  distribute,
  groupOf,
  snapMove,
  unionBox,
  unitsOf,
  type Moves,
} from "./share-arrange";
import { drawShareImage, type Box, type Layout } from "./share-render";
import {
  DEFAULT_POSITIONS,
  DEFAULT_SCENE,
  gridLines,
  gridStep,
  infoItems,
  routeOf,
  shareFileName,
  type ElementId,
  type Scene,
} from "./share-scene";
import { useBitmaps } from "./use-bitmaps";

const STORAGE_KEY = "runningmate-share-scene";

/** The last settings, so the next image starts from them (the photo is per activity). */
function storedScene(): Scene {
  try {
    const stored = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? "null") as Partial<Scene>;
    return stored
      ? {
          ...DEFAULT_SCENE,
          ...stored,
          route: { ...DEFAULT_SCENE.route, ...stored.route },
          info: {
            ...DEFAULT_SCENE.info,
            ...stored.info,
            positions: { ...DEFAULT_POSITIONS, ...stored.info?.positions },
          },
          groups: stored.groups ?? [],
          grid: { ...DEFAULT_SCENE.grid, ...stored.grid },
        }
      : DEFAULT_SCENE;
  } catch {
    return DEFAULT_SCENE;
  }
}

/**
 * Editing marks on top of the preview, never in the image: the grid (centre lines stronger),
 * outlines of the elements while the grid is shown, and the selection.
 */
function Overlay({
  scene,
  layout,
  selection,
}: {
  scene: Scene;
  layout: Layout;
  selection: ElementId[];
}) {
  const step = gridStep(scene);
  const stroke = Math.min(scene.width, scene.height) / 500;
  const line = (at: number, centre: number) => (Math.abs(at - centre) < 1e-6 ? 0.9 : 0.45);
  const rect = (box: Box, key: string, props: React.SVGProps<SVGRectElement>) => (
    <rect
      key={key}
      x={box.left}
      y={box.top}
      width={box.width}
      height={box.height}
      fill="none"
      {...props}
    />
  );
  const groups = scene.groups
    .map((group) => unionBox(group, layout))
    .filter((box): box is Box => box !== null);
  return (
    <svg
      className="pointer-events-none absolute inset-0 size-full"
      viewBox={`0 0 ${scene.width} ${scene.height}`}
      preserveAspectRatio="none"
      aria-hidden
    >
      {scene.grid.show && (
        <>
          {gridLines(scene.width, step).map((x) => (
            <line
              key={`x${x}`}
              x1={x}
              x2={x}
              y1={0}
              y2={scene.height}
              stroke="#38bdf8"
              strokeOpacity={line(x, scene.width / 2)}
              strokeWidth={stroke}
            />
          ))}
          {gridLines(scene.height, step).map((y) => (
            <line
              key={`y${y}`}
              y1={y}
              y2={y}
              x1={0}
              x2={scene.width}
              stroke="#38bdf8"
              strokeOpacity={line(y, scene.height / 2)}
              strokeWidth={stroke}
            />
          ))}
          {(Object.entries(layout) as [ElementId, Box][]).map(([id, box]) =>
            rect(box, `outline-${id}`, {
              stroke: "#38bdf8",
              strokeOpacity: 0.7,
              strokeWidth: stroke,
              strokeDasharray: `${stroke * 6} ${stroke * 6}`,
            }),
          )}
        </>
      )}
      {groups.map((box, i) =>
        rect(box, `group-${i}`, {
          stroke: "#a855f7",
          strokeWidth: stroke * 1.5,
          strokeDasharray: `${stroke * 10} ${stroke * 5}`,
        }),
      )}
      {selection.map((id) => {
        const box = layout[id];
        return box && rect(box, `selected-${id}`, { stroke: "#f97316", strokeWidth: stroke * 2.5 });
      })}
    </svg>
  );
}

/**
 * Builds an image for social media from the activity: the route, chosen facts and a
 * background, in a platform's size. The preview is the image itself, scaled down; drag the
 * route or the facts to place them.
 */
export function ShareTab({ activity }: { activity: ActivityDetail }) {
  const [scene, setScene] = useState(storedScene);
  const [imagePath, setImagePath] = useState<string | null>(null);
  const [fontsReady, setFontsReady] = useState(false);
  const [complete, setComplete] = useState(true);
  const [busy, setBusy] = useState(false);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const layoutRef = useRef<Layout>({});
  /** The drag in progress: where it started, the scene then and the moved elements' box. */
  const dragRef = useRef<{
    x: number;
    y: number;
    from: Scene;
    ids: ElementId[];
    box: Box | null;
  } | null>(null);
  const [selection, setSelection] = useState<ElementId[]>(["route"]);
  const shareRef = useRef<HTMLButtonElement>(null);
  const stageRef = useRef<HTMLDivElement>(null);
  const [stage, setStage] = useState({ width: 0, height: 0 });
  const [layout, setLayout] = useState<Layout>({});
  const { bitmap, version } = useBitmaps();
  const three = useColumns() === 3;

  const { data: points } = useSeries(activity.id);
  const route = useMemo(() => (points ? routeOf(points) : null), [points]);
  const items = useMemo(
    () => infoItems(activity, scene.info.fields),
    [activity, scene.info.fields],
  );
  const { data: media = [] } = useQuery({
    queryKey: ["media", activity.id],
    queryFn: () => api.listMedia(activity.id),
  });
  const photos = media.filter((m) => m.mediaType === "image" && !m.missing);
  const photo = imagePath ?? photos[0]?.filePath ?? null;

  useEffect(() => {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(scene));
  }, [scene]);
  useEffect(() => {
    void document.fonts.load('600 16px "Geist Variable"').finally(() => setFontsReady(true));
  }, []);

  // Drawn again whenever the scene changes or another map tile or the photo arrives.
  useEffect(() => {
    const ctx = canvasRef.current?.getContext("2d");
    if (!ctx || !fontsReady) return;
    let missing = false;
    const track = <T,>(image: T | undefined) => {
      if (image === undefined) missing = true;
      return image;
    };
    layoutRef.current = drawShareImage(ctx, scene, route, items, {
      tile: (tile, labels) =>
        track(
          bitmap(`tile:${scene.mapDark}:${labels}:${tile.z}/${tile.x}/${tile.y}`, () =>
            api.mapTile(scene.mapDark, labels, tile.z, tile.x, tile.y),
          ),
        ),
      background:
        scene.background === "image" && photo
          ? track(bitmap(`photo:${photo}`, () => api.readImage(photo)))
          : undefined,
    });
    setComplete(!missing);
    setLayout((current) =>
      JSON.stringify(current) === JSON.stringify(layoutRef.current) ? current : layoutRef.current,
    );
  }, [fontsReady, scene, route, items, photo, bitmap, version]);

  useEffect(() => {
    const element = stageRef.current;
    if (!element) return;
    const observer = new ResizeObserver(([entry]) =>
      setStage({ width: entry.contentRect.width, height: entry.contentRect.height }),
    );
    observer.observe(element);
    return () => observer.disconnect();
  }, []);
  // The image scaled to fit the stage with a small margin, never larger than it is.
  const fit = Math.min(1, (stage.width - 24) / scene.width, (stage.height - 24) / scene.height);
  const display = {
    width: Math.max(0, scene.width * fit),
    height: Math.max(0, scene.height * fit),
  };

  const set = (patch: Partial<Scene>) => setScene((current) => ({ ...current, ...patch }));
  /** Pointer position in image pixels. */
  const at = (event: React.PointerEvent<HTMLCanvasElement>) => {
    const rect = event.currentTarget.getBoundingClientRect();
    return [
      ((event.clientX - rect.left) / rect.width) * scene.width,
      ((event.clientY - rect.top) / rect.height) * scene.height,
    ];
  };
  const size = { width: scene.width, height: scene.height };
  // Hidden elements (unticked facts, a hidden route) drop out of the selection.
  const selected = selection.filter((id) => layout[id]);
  const units = unitsOf(selected, scene.groups);

  /** Topmost element under a point: facts lie above the route, later ones above earlier. */
  const elementAt = (x: number, y: number): ElementId | null => {
    const pad = Math.min(scene.width, scene.height) * 0.015;
    const hit = (box: Box | undefined) =>
      !!box &&
      x >= box.left - pad &&
      x <= box.left + box.width + pad &&
      y >= box.top - pad &&
      y <= box.top + box.height + pad;
    const facts = (Object.keys(layoutRef.current) as ElementId[]).filter((id) => id !== "route");
    return (
      facts.reverse().find((id) => hit(layoutRef.current[id])) ??
      (hit(layoutRef.current.route) ? "route" : null)
    );
  };

  /** Moves elements from where they were in `from` and keeps them selected. */
  const move = (from: Scene, moves: Moves) =>
    setScene((current) => applyMoves(current, from, moves));

  const onPointerDown = (event: React.PointerEvent<HTMLCanvasElement>) => {
    const [x, y] = at(event);
    const element = elementAt(x, y);
    if (!element) {
      if (!event.shiftKey) setSelection([]);
      return;
    }
    const group = groupOf(element, scene.groups);
    let next: ElementId[];
    if (event.shiftKey) {
      // Shift-click adds the element (with its group) or takes it out again.
      next = selected.includes(element)
        ? selected.filter((id) => !group.includes(id))
        : [...selected, ...group.filter((id) => !selected.includes(id))];
      setSelection(next);
      if (!next.includes(element)) return;
    } else {
      next = selected.includes(element) ? selected : group;
      setSelection(next);
    }
    const ids = next.filter((id) => layoutRef.current[id]);
    dragRef.current = { x, y, from: scene, ids, box: unionBox(ids, layoutRef.current) };
    event.currentTarget.setPointerCapture(event.pointerId);
  };
  const onPointerMove = (event: React.PointerEvent<HTMLCanvasElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    const [x, y] = at(event);
    let [dx, dy] = [x - drag.x, y - drag.y];
    // The moved elements together sit on the grid, unless Option is held.
    if (scene.grid.show && !event.altKey && drag.box) {
      [dx, dy] = snapMove(drag.box, dx, dy, size, gridStep(scene));
    }
    move(drag.from, Object.fromEntries(drag.ids.map((id) => [id, [dx, dy]])));
  };
  const onPointerUp = () => {
    dragRef.current = null;
  };
  // Arrow keys nudge the selection: a pixel, ten with Shift, a grid square while it's shown.
  const onKeyDown = (event: React.KeyboardEvent<HTMLDivElement>) => {
    const arrows: Record<string, [number, number]> = {
      ArrowLeft: [-1, 0],
      ArrowRight: [1, 0],
      ArrowUp: [0, -1],
      ArrowDown: [0, 1],
    };
    if (event.key === "Escape") setSelection([]);
    const arrow = arrows[event.key];
    if (!arrow || !selected.length) return;
    event.preventDefault();
    const by = scene.grid.show ? gridStep(scene) : event.shiftKey ? 10 : 1;
    move(scene, Object.fromEntries(selected.map((id) => [id, [arrow[0] * by, arrow[1] * by]])));
  };

  const arrange = (moves: Moves) => move(scene, moves);
  const group = () =>
    set({
      // An element is in one group at most: the new group takes it from any other.
      groups: [
        ...scene.groups
          .map((g) => g.filter((id) => !selected.includes(id)))
          .filter((g) => g.length > 1),
        selected,
      ],
    });
  const ungroup = () =>
    set({ groups: scene.groups.filter((g) => !g.some((id) => selected.includes(id))) });
  const grouped = scene.groups.some((g) => g.some((id) => selected.includes(id)));

  const png = () => canvasRef.current!.toDataURL("image/png").split(",")[1];
  const saveImage = async () => {
    const path = await save({
      defaultPath: `${shareFileName(activity)}.png`,
      filters: [{ name: "PNG", extensions: ["png"] }],
    });
    if (!path) return;
    setBusy(true);
    try {
      await api.saveShareImage(path, png());
      toast.success(t("Image saved"));
    } catch (error) {
      toast.error(t("Could not save the image: {{error}}", { error: String(error) }));
    } finally {
      setBusy(false);
    }
  };
  const share = async () => {
    const rect = shareRef.current!.getBoundingClientRect();
    setBusy(true);
    try {
      await api.shareImage(shareFileName(activity), png(), [
        rect.left,
        rect.top,
        rect.width,
        rect.height,
      ]);
    } catch (error) {
      toast.error(t("Could not share the image: {{error}}", { error: String(error) }));
    } finally {
      setBusy(false);
    }
  };
  const chooseImage = async () => {
    const path = await open({
      multiple: false,
      filters: [{ name: t("Images"), extensions: ["jpg", "jpeg", "png", "heic"] }],
    });
    if (typeof path === "string") setImagePath(path);
  };

  const isRide = activity.viewMode === "Cycling";
  const image = (
    <ImagePanel
      scene={scene}
      set={set}
      hasRoute={route !== null}
      isRide={isRide}
      photos={photos}
      photo={photo}
      onPhoto={setImagePath}
      onChoosePhoto={() => void chooseImage()}
    />
  );

  return (
    <div
      className={
        three
          ? "grid grid-cols-[300px_minmax(0,1fr)_300px] items-start gap-x-6"
          : "grid grid-cols-[minmax(0,1fr)_300px] items-start gap-x-6"
      }
    >
      {three && image}
      <div
        ref={stageRef}
        className="sticky top-0 flex h-[min(640px,calc(100vh-13rem))] items-center justify-center overflow-hidden rounded-[18px] border bg-muted"
      >
        {/* Sized in script, so the overlay covers exactly the scaled-down image. Focusable,
            for the arrow keys. */}
        <div
          tabIndex={0}
          onKeyDown={onKeyDown}
          className="relative shadow-md outline-none focus-visible:ring-3 focus-visible:ring-ring/50"
          style={{ width: display.width, height: display.height }}
        >
          <canvas
            ref={canvasRef}
            width={scene.width}
            height={scene.height}
            aria-label={t("Share image preview")}
            // A checkerboard shows through where the image is transparent.
            className="block size-full touch-none bg-[conic-gradient(#ccc_25%,#fff_0_50%,#ccc_0_75%,#fff_0)] bg-[length:16px_16px]"
            onPointerDown={onPointerDown}
            onPointerMove={onPointerMove}
            onPointerUp={onPointerUp}
            onPointerCancel={onPointerUp}
          />
          <Overlay scene={scene} layout={layout} selection={selected} />
        </div>
      </div>
      <div className="grid gap-3.5">
        {!three && image}
        <SelectionPanel
          scene={scene}
          set={set}
          shown={Object.keys(layout) as ElementId[]}
          selected={selected}
          units={units}
          isGrouped={grouped}
          isRide={isRide}
          onAlign={(alignment) => arrange(align(units, layout, alignment, size))}
          onDistribute={(axis) => arrange(distribute(units, layout, axis, size))}
          onGroup={group}
          onUngroup={ungroup}
          onReset={() =>
            setScene((current) => ({
              ...current,
              route: { ...current.route, x: DEFAULT_SCENE.route.x, y: DEFAULT_SCENE.route.y },
              info: { ...current.info, positions: DEFAULT_POSITIONS },
            }))
          }
        />
        <div className="grid grid-cols-2 gap-2">
          <Button size="xl" disabled={busy || !complete} onClick={() => void saveImage()}>
            {t("Save image…")}
          </Button>
          <Button
            ref={shareRef}
            variant="outline"
            size="xl"
            disabled={busy || !complete}
            onClick={() => void share()}
          >
            {busy && <Loader2 className="animate-spin" />}
            {t("Share…")}
          </Button>
        </div>
        {!complete && (
          <p role="status" className="text-[13px] text-muted-foreground">
            {t("Loading the map and photo…")}
          </p>
        )}
      </div>
    </div>
  );
}
