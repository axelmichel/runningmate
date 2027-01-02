import { Laptop, Smartphone, type LucideIcon } from "lucide-react";

import { t } from "@/i18n";
import { cn } from "@/lib/utils";

/** The strands of the logo between the two devices. */
const STRANDS = [
  "M100,125 Q150,40 200,125 Q250,210 300,125 Q250,40 200,125 Q150,210 100,125",
  "M95,130 Q145,45 205,125 Q255,205 305,130 Q255,45 205,125 Q145,205 95,130",
  "M105,120 Q155,35 195,125 Q245,215 295,120 Q245,35 195,125 Q155,215 105,120",
  "M90,135 Q140,50 210,125 Q260,200 310,135 Q260,50 210,125 Q140,200 90,135",
  "M110,115 Q160,30 190,125 Q240,220 290,115 Q240,30 190,125 Q160,220 110,115",
  "M85,140 Q135,55 215,125 Q265,195 315,140 Q265,55 215,125 Q135,195 85,140",
  "M115,110 Q165,25 185,125 Q235,225 285,110 Q235,25 185,125 Q165,225 115,110",
  "M80,145 Q130,60 220,125 Q270,190 320,145 Q270,60 220,125 Q130,190 80,145",
  "M120,105 Q170,20 180,125 Q230,230 280,105 Q230,20 180,125 Q170,230 120,105",
];
const STOPS = ["#35193e", "#701f5a", "#ad1759", "#e13342", "#f37651", "#f6b48f"];

function Device({ icon: Icon, name }: { icon: LucideIcon; name: string }) {
  return (
    <span className="flex w-[76px] flex-col items-center gap-2 text-[13px] leading-[17px] font-medium">
      <span className="flex size-14 items-center justify-center rounded-[17px] border bg-page">
        <Icon className="size-[26px]" strokeWidth={1.75} />
      </span>
      {name}
    </span>
  );
}

/** iPhone and Mac with what goes between them; faded as long as nothing can. */
export function SyncWave({ isConnected }: { isConnected: boolean }) {
  return (
    <div className="flex items-center justify-between">
      <Device icon={Smartphone} name="iPhone" />
      <svg
        viewBox="72 58 256 134"
        aria-hidden
        className={cn("h-[78px] w-[148px] shrink-0", !isConnected && "opacity-30")}
      >
        <defs>
          <linearGradient
            id="sync-wave"
            gradientUnits="userSpaceOnUse"
            x1="80"
            y1="125"
            x2="320"
            y2="125"
          >
            {STOPS.map((color, i) => (
              <stop key={color} offset={`${i * 20}%`} stopColor={color} />
            ))}
          </linearGradient>
        </defs>
        <g fill="none" stroke="url(#sync-wave)" strokeWidth="2" strokeLinecap="round">
          {STRANDS.map((d) => (
            <path key={d} d={d} />
          ))}
        </g>
      </svg>
      <Device icon={Laptop} name={t("Mac")} />
    </div>
  );
}
