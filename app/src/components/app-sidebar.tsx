import { LayoutDashboard, Smartphone, type LucideIcon } from "lucide-react";
import { useEffect, useEffectEvent } from "react";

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
import { VIEW_MODES, type ViewMode } from "@/features/activities/view-mode";
import type { SyncState } from "@/features/connectors/sync-state";
import type { SidePanel } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { isMac } from "@/lib/platform";
import { cn } from "@/lib/utils";

import { FOOTER, GROUPS, pageTitle, type Destination, type Entry, type Page } from "./navigation";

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

/** A small button below an entry, for a page without one of its own. */
function SubButton({
  label,
  icon: Icon,
  isActive,
  onClick,
}: {
  label: string;
  icon: LucideIcon;
  isActive: boolean;
  onClick: () => void;
}) {
  return (
    <Tooltip>
      <TooltipTrigger asChild>
        <button
          type="button"
          aria-label={label}
          aria-current={isActive ? "page" : undefined}
          className={cn(
            "flex h-8 items-center justify-center rounded-[8px] text-sidebar-muted ring-sidebar-ring outline-none hover:bg-sidebar-foreground/5 hover:text-sidebar-foreground focus-visible:ring-2 group-data-[collapsible=icon]:h-6",
            isActive && "bg-sidebar-active text-white hover:bg-sidebar-active hover:text-white",
          )}
          onClick={onClick}
        >
          <Icon className="size-[18px]" />
        </button>
      </TooltipTrigger>
      <TooltipContent side="right">{label}</TooltipContent>
    </Tooltip>
  );
}

/** Below the entry of the activities: their list, per sport, and the former start page. */
function ActivityButtons({
  page,
  viewMode,
  onViewModeChange,
  onDashboard,
}: {
  page: Page;
  viewMode: ViewMode;
  onViewModeChange: (mode: ViewMode) => void;
  onDashboard: () => void;
}) {
  return (
    <div className="grid grid-cols-5 gap-0.5 py-0.5 pl-8 group-data-[collapsible=icon]:grid-cols-2 group-data-[collapsible=icon]:pl-0">
      <div role="group" aria-label={t("List of activities")} className="contents">
        {VIEW_MODES.map(({ mode, label, icon }) => (
          <SubButton
            key={mode}
            label={t(label)}
            icon={icon}
            isActive={page === "activities" && viewMode === mode}
            onClick={() => onViewModeChange(mode)}
          />
        ))}
      </div>
      <SubButton
        label={t(pageTitle("dashboard"))}
        icon={LayoutDashboard}
        isActive={page === "dashboard"}
        onClick={onDashboard}
      />
    </div>
  );
}

function StateOfSync({ state: { text, isCurrent } }: { state: SyncState }) {
  return (
    <Tooltip>
      <TooltipTrigger asChild>
        <div
          role="img"
          aria-label={text}
          className="mt-3 flex items-center gap-2.5 border-t p-3 pb-0 text-[13px] leading-[17px] text-sidebar-muted group-data-[collapsible=icon]:mt-0 group-data-[collapsible=icon]:justify-center group-data-[collapsible=icon]:border-0 group-data-[collapsible=icon]:px-0 group-data-[collapsible=icon]:pt-2.5"
        >
          <span className="relative shrink-0">
            <Smartphone className="size-5" />
            {isCurrent && (
              <span className="absolute -right-1 -bottom-0.5 hidden size-[9px] rounded-full bg-success group-data-[collapsible=icon]:block" />
            )}
          </span>
          <span className="group-data-[collapsible=icon]:hidden">{text}</span>
        </div>
      </TooltipTrigger>
      <TooltipContent side="right">{text}</TooltipContent>
    </Tooltip>
  );
}

type AppSidebarProps = {
  page: Page;
  /** The sport of the list of activities. */
  viewMode: ViewMode;
  onViewModeChange: (mode: ViewMode) => void;
  onOpen: (destination: Destination) => void;
  searchOpen: boolean;
  sync: SyncState | null;
  /** Whether it is open, and over the content where there is no room beside it. */
  panel: SidePanel;
};

export function AppSidebar({
  page,
  viewMode,
  onViewModeChange,
  onOpen,
  searchOpen,
  sync,
  panel,
}: AppSidebarProps) {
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
      isActive={entry.id === "search" ? searchOpen : entry.id === page}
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
              <SidebarMenu className="gap-0.5">
                {group.entries.map((entry) =>
                  entry.id === "calendar" ? (
                    <li key={entry.id} className="list-none">
                      <ul>{button(entry)}</ul>
                      <ActivityButtons
                        page={page}
                        viewMode={viewMode}
                        onViewModeChange={(mode) => andClose(() => onViewModeChange(mode))()}
                        onDashboard={andClose(() => onOpen("dashboard"))}
                      />
                    </li>
                  ) : (
                    button(entry)
                  ),
                )}
              </SidebarMenu>
            </div>
          ))}
        </SidebarContent>
        <SidebarFooter className="gap-0 px-3 pt-3 pb-[18px]">
          <SidebarMenu className="gap-0.5">{FOOTER.map(button)}</SidebarMenu>
          {sync && <StateOfSync state={sync} />}
        </SidebarFooter>
      </Sidebar>
    </>
  );
}
