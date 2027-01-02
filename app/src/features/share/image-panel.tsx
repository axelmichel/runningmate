import { convertFileSrc } from "@tauri-apps/api/core";
import { Image, Map } from "lucide-react";
import { useState, type CSSProperties, type ReactNode } from "react";

import type { Media } from "@/bindings/Media";
import { Choices } from "@/components/choice";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { ColorField, Range, Section, SizeInput, Swatch, Tick } from "./share-controls";
import { SIZE_PRESETS, STAT_KEYS, STAT_LABELS, type Scene } from "./share-scene";

const CHECKERBOARD =
  "bg-[conic-gradient(#ccc_25%,#fff_0_50%,#ccc_0_75%,#fff_0)] bg-[length:12px_12px]";

/** What the image is: its size, what is behind everything, and what is on it. */
export function ImagePanel({
  scene,
  set,
  hasRoute,
  isRide,
  photos,
  photo,
  onPhoto,
  onChoosePhoto,
}: {
  scene: Scene;
  set: (patch: Partial<Scene>) => void;
  hasRoute: boolean;
  isRide: boolean;
  /** Pictures of the activity, and the path of the one behind everything. */
  photos: Media[];
  photo: string | null;
  onPhoto: (path: string) => void;
  onChoosePhoto: () => void;
}) {
  const [isCustom, setIsCustom] = useState(false);
  const { width, height, background, mapDark, info } = scene;
  const preset = SIZE_PRESETS.find((p) => p.width === width && p.height === height);
  const size = isCustom || !preset ? "custom" : preset.id;

  const backgrounds: {
    label: string;
    patch: Partial<Scene>;
    className?: string;
    style?: CSSProperties;
    icon?: ReactNode;
    isDisabled?: boolean;
  }[] = [
    {
      label: t("Gradient"),
      patch: { background: "gradient" },
      style: {
        background: `linear-gradient(${scene.gradientAngle}deg, ${scene.gradientFrom}, ${scene.gradientTo})`,
      },
    },
    {
      label: t("Single colour"),
      patch: { background: "color" },
      style: { background: scene.color },
    },
    {
      label: t("Photo"),
      patch: { background: "image" },
      className: "bg-muted text-muted-foreground",
      icon: <Image className="size-[18px]" />,
    },
    {
      label: t("Light map"),
      patch: { background: "map", mapDark: false },
      className: "bg-[#e8e8e8] text-[#525252]",
      icon: <Map className="size-[18px]" />,
      isDisabled: !hasRoute,
    },
    {
      label: t("Dark map"),
      patch: { background: "map", mapDark: true },
      className: "bg-[#1e1e1e] text-[#d4d4d4]",
      icon: <Map className="size-[18px]" />,
      isDisabled: !hasRoute,
    },
    { label: t("Transparent"), patch: { background: "transparent" }, className: CHECKERBOARD },
  ];

  return (
    <Card className="gap-5 rounded-[18px] px-4 py-4">
      <Section title={t("Size")}>
        <Choices
          label={t("Size")}
          options={[
            ...SIZE_PRESETS.map(({ id, label }) => ({ value: id as string, label: t(label) })),
            { value: "custom", label: t("Custom size") },
          ]}
          value={size}
          onChange={(id) => {
            const next = SIZE_PRESETS.find((p) => p.id === id);
            setIsCustom(!next);
            if (next) set({ width: next.width, height: next.height });
          }}
        />
        {size === "custom" ? (
          <div className="grid grid-cols-2 gap-2">
            <SizeInput label={t("Width (px)")} value={width} onChange={(width) => set({ width })} />
            <SizeInput
              label={t("Height (px)")}
              value={height}
              onChange={(height) => set({ height })}
            />
          </div>
        ) : (
          <p className="text-[13px] text-muted-foreground tabular-nums">
            {`${width} × ${height} px`}
          </p>
        )}
      </Section>

      <Section title={t("Background")}>
        <div role="group" aria-label={t("Background")} className="flex flex-wrap gap-2">
          {backgrounds.map(({ label, patch, icon, ...look }) => (
            <Swatch
              key={label}
              label={label}
              isChosen={
                background === patch.background &&
                (patch.mapDark === undefined || patch.mapDark === mapDark)
              }
              onClick={() => set(patch)}
              {...look}
            >
              {icon}
            </Swatch>
          ))}
        </div>
        {background === "color" && (
          <ColorField
            label={t("Colour")}
            value={scene.color}
            onChange={(color) => set({ color })}
          />
        )}
        {background === "gradient" && (
          <>
            <ColorField
              label={t("From")}
              value={scene.gradientFrom}
              onChange={(gradientFrom) => set({ gradientFrom })}
            />
            <ColorField
              label={t("To")}
              value={scene.gradientTo}
              onChange={(gradientTo) => set({ gradientTo })}
            />
            <Range
              label={t("Direction")}
              text={`${scene.gradientAngle}°`}
              min={0}
              max={360}
              step={5}
              value={scene.gradientAngle}
              onChange={(gradientAngle) => set({ gradientAngle })}
            />
          </>
        )}
        {background === "image" && (
          <>
            <div className="grid grid-cols-4 gap-1.5">
              {photos.map(({ id, filePath }) => (
                <button
                  key={id}
                  type="button"
                  title={filePath}
                  aria-pressed={photo === filePath}
                  className={cn(
                    "aspect-square overflow-hidden rounded-lg border-2",
                    photo === filePath ? "border-primary" : "border-transparent",
                  )}
                  onClick={() => onPhoto(filePath)}
                >
                  <img src={convertFileSrc(filePath)} alt="" className="size-full object-cover" />
                </button>
              ))}
            </div>
            <Button variant="outline" className="h-10 rounded-[13px]" onClick={onChoosePhoto}>
              {t("Choose image…")}
            </Button>
            {!photo && (
              <p className="text-[13px] text-muted-foreground">
                {t("This activity has no photos; choose an image.")}
              </p>
            )}
          </>
        )}
        {(background === "image" || background === "map") && (
          <Range
            label={t("Darken")}
            text={`${formatNumber(scene.dim * 100)} %`}
            min={0}
            max={0.8}
            step={0.05}
            value={scene.dim}
            onChange={(dim) => set({ dim })}
          />
        )}
      </Section>

      <Section title={t("Details")}>
        <Tick
          label={hasRoute ? t("Show the route") : t("This activity has no GPS track.")}
          isOn={scene.route.show && hasRoute}
          isDisabled={!hasRoute}
          onChange={(show) => set({ route: { ...scene.route, show } })}
        />
        <Tick
          label={t("Show the facts")}
          isOn={info.show}
          onChange={(show) => set({ info: { ...info, show } })}
        />
        {info.show && (
          <div className="grid grid-cols-2 gap-x-3 gap-y-1">
            {STAT_KEYS.map((key) => (
              <Tick
                key={key}
                label={key === "pace" && isRide ? t("Average speed") : t(STAT_LABELS[key])}
                isOn={info.fields.includes(key)}
                onChange={(isOn) =>
                  set({
                    info: {
                      ...info,
                      // Kept in the fixed order, whatever order they're ticked in.
                      fields: STAT_KEYS.filter((k) => (k === key ? isOn : info.fields.includes(k))),
                    },
                  })
                }
              />
            ))}
          </div>
        )}
      </Section>
    </Card>
  );
}
