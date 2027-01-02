import { getCurrentWebview } from "@tauri-apps/api/webview";
import { useEffect, useEffectEvent, useState, type RefObject } from "react";

/**
 * Files dragged from Finder (or Photos) onto `area`; returns whether some are over it now. Tauri
 * reports drops for the whole window with physical coordinates, so it checks where they land.
 */
export function useFileDrop(
  area: RefObject<HTMLElement | null>,
  onDrop: (paths: string[]) => void,
): boolean {
  const [isOver, setOver] = useState(false);
  const drop = useEffectEvent(onDrop);
  useEffect(() => {
    const inside = (x: number, y: number) => {
      const box = area.current?.getBoundingClientRect();
      const scale = window.devicePixelRatio || 1;
      const [cx, cy] = [x / scale, y / scale];
      return Boolean(box && cx >= box.left && cx <= box.right && cy >= box.top && cy <= box.bottom);
    };
    const unlisten = getCurrentWebview().onDragDropEvent(({ payload }) => {
      if (payload.type === "leave") setOver(false);
      else if (payload.type === "enter" || payload.type === "over") {
        setOver(inside(payload.position.x, payload.position.y));
      } else if (payload.type === "drop") {
        setOver(false);
        if (inside(payload.position.x, payload.position.y)) drop(payload.paths);
      }
    });
    return () => {
      void unlisten.then((stop) => stop());
    };
  }, [area]);
  return isOver;
}
