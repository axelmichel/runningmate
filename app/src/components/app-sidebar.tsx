import { RefreshCw, Smartphone } from "lucide-react";
import { useEffect, useEffectEvent } from "react";

import { Progress } from "@/components/ui/progress";
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarMenu,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarTrigger,
} from "@/components/ui/sidebar";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import type { SyncState } from "@/features/connectors/sync-state";
import type { SidePanel } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { isMac } from "@/lib/platform";
import { cn } from "@/lib/utils";

import { FOOTER, GROUPS, type Destination, type Entry, type Page } from "./navigation";

function EntryButton({
  entry: { label, icon: Icon, shortcut },
  isActive,
  onClick,
}: {
  entry: Entry;
  isActive: boolean;
  onClick: () => void;
}) {
  return (
    <SidebarMenuItem>
      <SidebarMenuButton
        isActive={isActive}
        aria-current={isActive ? "page" : undefined}
        tooltip={`${t(label)} (${shortcut})`}
        className={cn(
          "h-10 gap-3 rounded-[12px] px-3 text-[15px] font-medium text-sidebar-muted hover:bg-sidebar-foreground/5 hover:text-sidebar-foreground [&_svg]:size-5",
          "data-active:bg-sidebar-active data-active:text-white data-active:hover:bg-sidebar-active data-active:hover:text-white",
          "group-data-[collapsible=icon]:h-[42px]! group-data-[collapsible=icon]:w-12! group-data-[collapsible=icon]:justify-center group-data-[collapsible=icon]:p-0!",
        )}
        onClick={onClick}
      >
        <Icon />
        <span className="group-data-[collapsible=icon]:sr-only">{t(label)}</span>
      </SidebarMenuButton>
    </SidebarMenuItem>
  );
}

/** How far the sync is, or how the last one ended; leads to the connection with the iPhone. */
function StateOfSync({
  state: { text, running, isCurrent },
  onClick,
}: {
  state: SyncState;
  onClick: () => void;
}) {
  return (
    <Tooltip>
      <TooltipTrigger asChild>
        <button
          type="button"
          data-slot="sync-state"
          aria-label={text}
          onClick={onClick}
          className="mt-3 flex cursor-pointer items-center gap-2.5 overflow-x-clip border-t p-3 pb-0 text-left text-[13px] leading-[17px] text-sidebar-muted outline-none hover:text-sidebar-foreground focus-visible:text-sidebar-foreground focus-visible:underline group-data-[collapsible=icon]:mt-0 group-data-[collapsible=icon]:justify-center group-data-[collapsible=icon]:border-0 group-data-[collapsible=icon]:px-0 group-data-[collapsible=icon]:pt-2.5"
        >
          <span className="relative shrink-0">
            {running ? (
              <RefreshCw className="size-5 animate-spin" />
            ) : (
              <Smartphone className="size-5" />
            )}
            {isCurrent && !running && (
              <span className="absolute -right-1 -bottom-0.5 hidden size-[9px] rounded-full bg-success group-data-[collapsible=icon]:block" />
            )}
          </span>
          {/* As wide as in the open sidebar from the start, so that it doesn't wrap anew while that opens. */}
          <span className="w-[152px] shrink-0 break-words group-data-[collapsible=icon]:hidden">
            {text}
            {running && (
              <Progress
                value={running.percent}
                className={cn("mt-1.5", running.percent === null && "animate-pulse")}
              />
            )}
          </span>
        </button>
      </TooltipTrigger>
      <TooltipContent side="right">{text}</TooltipContent>
    </Tooltip>
  );
}

type AppSidebarProps = {
  page: Page;
  onOpen: (destination: Destination) => void;
  sync: SyncState | null;
  onSync: () => void;
  /** Whether it is open, and over the content where there is no room beside it. */
  panel: SidePanel;
};

export function AppSidebar({ page, onOpen, sync, onSync, panel }: AppSidebarProps) {
  const { floats } = panel;
  const close = useEffectEvent(() => panel.setOpen(false));
  useEffect(() => {
    if (!floats) return;
    const onKeyDown = (event: KeyboardEvent) => event.key === "Escape" && close();
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [floats]);

  /** Over the content it would hide what was just opened. */
  const andClose = (action: () => void) => () => {
    if (floats) panel.setOpen(false);
    action();
  };
  const button = (entry: Entry) => (
    <EntryButton
      key={entry.id}
      entry={entry}
      isActive={entry.id === page}
      onClick={andClose(() => onOpen(entry.id))}
    />
  );

  return (
    <>
      {floats && (
        <div
          aria-hidden
          data-slot="sidebar-backdrop"
          className="fixed inset-0 z-10 bg-black/20"
          onClick={() => panel.setOpen(false)}
        />
      )}
      <Sidebar collapsible="icon" className={cn(floats && "z-20 shadow-xl")}>
        {/* The window's own buttons lie over the top left on macOS. */}
        <div
          data-tauri-drag-region
          className={cn(
            "flex h-(--titlebar-height) shrink-0 items-center justify-end px-3",
            "group-data-[collapsible=icon]:justify-center",
            isMac &&
              "group-data-[collapsible=icon]:h-[86px] group-data-[collapsible=icon]:items-end group-data-[collapsible=icon]:pb-1.5",
          )}
        >
          <SidebarTrigger
            title="⌘B"
            aria-expanded={panel.open}
            className="h-9 w-10 rounded-[10px] text-sidebar-muted aria-expanded:bg-transparent aria-expanded:text-sidebar-muted hover:bg-sidebar-foreground/5 hover:text-sidebar-foreground [&_svg]:size-[19px]"
          />
        </div>
        {/* Scrolls in a low window, collapsed too. */}
        <SidebarContent
          role="navigation"
          aria-label={t("Main navigation")}
          className="px-3 group-data-[collapsible=icon]:overflow-x-hidden group-data-[collapsible=icon]:overflow-y-auto"
        >
          {GROUPS.map((group) => (
            <div key={group.label ?? ""}>
              {group.label && (
                <>
                  <div className="px-3 pt-4 pb-1.5 text-xs text-sidebar-muted group-data-[collapsible=icon]:hidden">
                    {t(group.label)}
                  </div>
                  <div className="mx-auto my-2 hidden w-7 border-t group-data-[collapsible=icon]:block" />
                </>
              )}
              <SidebarMenu className="gap-0.5">{group.entries.map(button)}</SidebarMenu>
            </div>
          ))}
        </SidebarContent>
        <SidebarFooter className="gap-0 px-3 pt-3 pb-[18px]">
          <SidebarMenu className="gap-0.5">{FOOTER.map(button)}</SidebarMenu>
          {sync && <StateOfSync state={sync} onClick={andClose(onSync)} />}
        </SidebarFooter>
      </Sidebar>
    </>
  );
}
