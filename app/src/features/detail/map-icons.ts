import { divIcon } from "leaflet";

import { cn } from "@/lib/utils";

/** A disc on the map, with a text in it if there is one. */
export const markIcon = (text: string, size: number, className: string) =>
  divIcon({ className: cn("map-mark", className), html: text, iconSize: [size, size] });

/** Points to be dragged. */
export const HANDLE_ICON = markIcon("", 18, "map-handle");
export const GRAB_ICON = markIcon("", 18, "map-grab");
