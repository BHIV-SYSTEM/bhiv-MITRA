// components/shell/Sidebar.tsx — Navigation + conversation history (responsive)
import React from 'react';
import { motion, AnimatePresence } from 'framer-motion';
import {
  MessageCircle, Calendar, CheckSquare, Bell, BookOpen,
  Settings, ChevronLeft, ChevronRight, Play, X, User, TrendingUp, Clock,
  SquarePen, Trash2,
} from 'lucide-react';
import { cn } from '../../lib/utils';
import { useCompanionStore, resolveDisplayName } from '../../store/companion.store';

interface NavItem {
  id:    string;
  icon:  React.ReactNode;
  label: string;
  badge?: number;
}

const navItems: NavItem[] = [
  { id: 'chat',        icon: <MessageCircle size={15} />, label: 'Companion' },
  { id: 'analytics',   icon: <TrendingUp    size={15} />, label: 'Analytics & Habits' },
  { id: 'calendar',    icon: <Calendar      size={15} />, label: 'Calendar' },
  { id: 'tasks',       icon: <CheckSquare   size={15} />, label: 'Tasks' },
  { id: 'reminders',   icon: <Bell          size={15} />, label: 'Reminders' },
  { id: 'knowledge',   icon: <BookOpen      size={15} />, label: 'Knowledge' },
  { id: 'workflows',   icon: <Play          size={15} />, label: 'Workflows' },
];

interface Props {
  activeSection?: string;
  onSectionChange?: (id: string) => void;
}

/* ── Desktop / Tablet Sidebar (grid-embedded) ─────────── */
const DesktopSidebar: React.FC<Props> = ({
  activeSection = 'chat', onSectionChange,
}) => {
  const {
    sidebar, toggleSidebar, chatSessions, activeChatId,
    startNewChat, switchChatSession, deleteChatSession,
  } = useCompanionStore();
  const collapsed = sidebar === 'collapsed';

  return (
    <aside className={cn(
      'zone-sidebar bg-surface-raised border-r border-border-subtle flex flex-col overflow-hidden transition-all duration-300',
    )}>
      {/* New Chat Button */}
      <div className="px-2 pt-3 pb-1">
        <button
          onClick={() => {
            startNewChat();
            onSectionChange?.('chat');
          }}
          className="w-full flex items-center gap-2.5 px-2.5 py-2 rounded-lg bg-surface-elevated border border-border-subtle text-text-primary hover:border-brand/40 hover:bg-surface-overlay transition-all text-left"
          title="New chat"
        >
          <SquarePen size={15} className="flex-shrink-0 text-brand-light" />
          {!collapsed && <span className="text-xs font-medium whitespace-nowrap">New chat</span>}
        </button>
      </div>

      {/* Nav items + Recents */}
      <nav className="flex-1 py-2 px-2 space-y-0.5 overflow-y-auto" role="navigation" aria-label="Main navigation">
        {navItems.map(item => {
          const active = activeSection === item.id;
          return (
            <button
              key={item.id}
              id={`nav-${item.id}`}
              onClick={() => onSectionChange?.(item.id)}
              aria-current={active ? 'page' : undefined}
              className={cn(
                'w-full flex items-center gap-3 px-2.5 py-2 rounded-lg transition-all duration-150 text-left group',
                active
                  ? 'bg-brand-muted text-brand-light'
                  : 'text-text-muted hover:text-text-secondary hover:bg-surface-overlay',
              )}
            >
              <span className={cn('flex-shrink-0', active ? 'text-brand-light' : '')}>
                {item.icon}
              </span>
              <AnimatePresence>
                {!collapsed && (
                  <motion.span
                    initial={{ opacity: 0, width: 0 }}
                    animate={{ opacity: 1, width: 'auto' }}
                    exit={{ opacity: 0, width: 0 }}
                    transition={{ duration: 0.2 }}
                    className="text-xs font-medium whitespace-nowrap overflow-hidden"
                  >
                    {item.label}
                  </motion.span>
                )}
              </AnimatePresence>
              {item.badge && item.badge > 0 && (
                <span className="ml-auto w-4 h-4 bg-brand rounded-full text-2xs text-white flex items-center justify-center flex-shrink-0">
                  {item.badge}
                </span>
              )}
            </button>
          );
        })}

        {/* Recents Chat History (ChatGPT-style) */}
        {!collapsed && (
          <div className="pt-4 pb-2">
            <div className="px-2.5 pb-1.5 text-[11px] font-semibold text-text-muted uppercase tracking-wider">
              Recents
            </div>
            {chatSessions.length === 0 ? (
              <p className="px-2.5 py-1 text-[11px] text-text-muted/70">No recent chats yet</p>
            ) : (
              <div className="space-y-0.5">
                {chatSessions.map(session => {
                  const isCurrent = activeChatId === session.id && activeSection === 'chat';
                  return (
                    <div
                      key={session.id}
                      className={cn(
                        'group flex items-center gap-1 px-2.5 py-1.5 rounded-lg cursor-pointer transition-all',
                        isCurrent
                          ? 'bg-surface-overlay text-text-primary'
                          : 'text-text-secondary hover:bg-surface-overlay/70 hover:text-text-primary',
                      )}
                      onClick={() => {
                        switchChatSession(session.id);
                        onSectionChange?.('chat');
                      }}
                    >
                      <span className="flex-1 text-xs truncate">{session.title}</span>
                      <button
                        onClick={(e) => {
                          e.stopPropagation();
                          deleteChatSession(session.id);
                        }}
                        className="opacity-0 group-hover:opacity-100 p-1 rounded hover:text-red-400 text-text-muted transition-opacity"
                        title="Delete chat"
                      >
                        <Trash2 size={12} />
                      </button>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        )}
      </nav>

      {/* Footer */}
      <div className="px-2 pb-3 space-y-0.5 border-t border-border-subtle pt-2">
        <button onClick={() => {
          const fn = (window as any).__MITRA_TOGGLE_HISTORY__;
          if (fn) fn();
        }} className={cn(
          'w-full flex items-center gap-3 px-2.5 py-2 rounded-lg transition-all duration-150 text-text-muted hover:text-text-secondary hover:bg-surface-overlay cursor-pointer',
        )} title="Chat History">
          <Clock size={15} />
          <AnimatePresence>
            {!collapsed && (
              <motion.span
                initial={{ opacity: 0 }}
                animate={{ opacity: 1 }}
                exit={{ opacity: 0 }}
                className="text-xs font-medium"
              >
                Chat History
              </motion.span>
            )}
          </AnimatePresence>
        </button>

        <button onClick={() => {
          const fn = (window as any).__MITRA_SETTINGS__;
          if (fn) fn();
        }} className={cn(
          'w-full flex items-center gap-3 px-2.5 py-2 rounded-lg transition-all duration-150 text-text-muted hover:text-text-secondary hover:bg-surface-overlay',
        )}>
          <Settings size={15} />
          <AnimatePresence>
            {!collapsed && (
              <motion.span
                initial={{ opacity: 0 }}
                animate={{ opacity: 1 }}
                exit={{ opacity: 0 }}
                className="text-xs font-medium"
              >
                Settings
              </motion.span>
            )}
          </AnimatePresence>
        </button>

        {/* Collapse toggle */}
        <button
          id="sidebar-collapse-toggle"
          onClick={toggleSidebar}
          className="w-full flex items-center gap-3 px-2.5 py-2 rounded-lg transition-all duration-150 text-text-muted hover:text-text-secondary hover:bg-surface-overlay"
          aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}
        >
          {collapsed ? <ChevronRight size={15} /> : <ChevronLeft size={15} />}
          <AnimatePresence>
            {!collapsed && (
              <motion.span
                initial={{ opacity: 0 }}
                animate={{ opacity: 1 }}
                exit={{ opacity: 0 }}
                className="text-xs font-medium"
              >
                Collapse
              </motion.span>
            )}
          </AnimatePresence>
        </button>

        <AnimatePresence>
          {!collapsed && (
            <motion.div
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              className="pt-2 px-1 flex items-center justify-center gap-2 text-[10px] text-text-muted/70"
            >
              <a href="/terms.html" target="_blank" rel="noopener noreferrer" className="hover:text-brand-light transition-colors cursor-pointer bg-transparent border-0 p-0 text-[10px] text-text-muted/70 inline-block">Terms</a>
              <span>·</span>
              <a href="/privacy.html" target="_blank" rel="noopener noreferrer" className="hover:text-brand-light transition-colors cursor-pointer bg-transparent border-0 p-0 text-[10px] text-text-muted/70 inline-block">Privacy</a>
            </motion.div>
          )}
        </AnimatePresence>
      </div>
    </aside>
  );
};

/* ── Mobile Sidebar Drawer (overlay) ──────────────────── */
const MobileSidebarDrawer: React.FC<Props> = ({
  activeSection = 'chat', onSectionChange,
}) => {
  const {
    mobileMenuOpen, setMobileMenuOpen, userName, userEmail, isGuest,
    chatSessions, activeChatId, startNewChat, switchChatSession, deleteChatSession,
  } = useCompanionStore();
  const displayName = resolveDisplayName({ name: userName, email: userEmail }, isGuest);

  const handleNav = (id: string) => {
    onSectionChange?.(id);
    setMobileMenuOpen(false);
  };

  return (
    <AnimatePresence>
      {mobileMenuOpen && (
        <>
          {/* Backdrop */}
          <motion.div
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.2 }}
            className="mobile-overlay-backdrop"
            onClick={() => setMobileMenuOpen(false)}
            aria-hidden="true"
          />

          {/* Drawer */}
          <motion.aside
            initial={{ x: '-100%' }}
            animate={{ x: 0 }}
            exit={{ x: '-100%' }}
            transition={{ type: 'spring', damping: 28, stiffness: 300 }}
            className="mobile-sidebar-drawer"
            role="dialog"
            aria-label="Navigation menu"
          >
            {/* Header */}
            <div className="flex items-center justify-between px-4 py-4 border-b border-border-subtle">
              <div className="flex items-center gap-2.5">
                <div className="w-9 h-9 rounded-xl bg-brand-muted border border-brand/30 flex items-center justify-center">
                  <span className="text-brand-light text-sm font-bold">M</span>
                </div>
                <div className="min-w-0">
                  <p className="text-sm font-bold text-text-primary">Mitra</p>
                  <p className="text-2xs text-text-muted truncate">Hey, {displayName} 👋</p>
                </div>
              </div>
              <button
                onClick={() => setMobileMenuOpen(false)}
                className="w-10 h-10 min-w-[40px] flex items-center justify-center rounded-xl hover:bg-surface-overlay active:scale-95 transition-all"
                aria-label="Close menu"
              >
                <X size={18} className="text-text-muted" />
              </button>
            </div>

            {/* Nav items + Recents */}
            <nav className="flex-1 py-3 px-3 space-y-1 overflow-y-auto" role="navigation" aria-label="Main navigation">
              <button
                onClick={() => {
                  startNewChat();
                  handleNav('chat');
                }}
                className="w-full flex items-center gap-3 px-3.5 py-2.5 mb-2 rounded-xl bg-surface-elevated border border-border-subtle text-text-primary hover:border-brand/40 transition-all text-left cursor-pointer"
              >
                <SquarePen size={16} className="text-brand-light flex-shrink-0" />
                <span className="text-sm font-medium">New chat</span>
              </button>
              {navItems.map(item => {
                const active = activeSection === item.id;
                return (
                  <button
                    key={item.id}
                    id={`mobile-nav-${item.id}`}
                    onClick={() => handleNav(item.id)}
                    aria-current={active ? 'page' : undefined}
                    className={cn(
                      'w-full flex items-center gap-3 px-3.5 py-3 min-h-[44px] rounded-xl transition-all duration-150 text-left cursor-pointer',
                      active
                        ? 'bg-brand-muted text-brand-light font-semibold'
                        : 'text-text-secondary hover:bg-surface-overlay active:bg-surface-overlay',
                    )}
                  >
                    <span className={cn('flex-shrink-0', active ? 'text-brand-light' : '')}>
                      {item.icon}
                    </span>
                    <span className="text-sm">{item.label}</span>
                    {item.badge && item.badge > 0 && (
                      <span className="ml-auto w-5 h-5 bg-brand rounded-full text-xs text-white flex items-center justify-center flex-shrink-0">
                        {item.badge}
                      </span>
                    )}
                  </button>
                );
              })}

              {/* Chat History in mobile navigation */}
              <button
                onClick={() => {
                  setMobileMenuOpen(false);
                  const fn = (window as any).__MITRA_TOGGLE_HISTORY__;
                  if (fn) fn();
                }}
                className="w-full flex items-center gap-3 px-3.5 py-3 min-h-[44px] rounded-xl text-text-secondary hover:bg-surface-overlay active:bg-surface-overlay transition-all text-left cursor-pointer"
              >
                <Clock size={16} className="text-cyan-400 flex-shrink-0" />
                <span className="text-sm">Chat History</span>
              </button>

              {/* Integrations shortcut in mobile navigation */}
              <button
                onClick={() => {
                  setMobileMenuOpen(false);
                  const fn = (window as any).__MITRA_INTEGRATIONS__;
                  if (fn) fn();
                }}
                className="w-full flex items-center gap-3 px-3.5 py-3 min-h-[44px] rounded-xl text-text-secondary hover:bg-surface-overlay active:bg-surface-overlay transition-all text-left cursor-pointer"
              >
                <span className="flex-shrink-0 text-sky-400">🔌</span>
                <span className="text-sm">Integrations & Cloud Sync</span>
              </button>

              {/* Recents Chat History */}
              <div className="pt-4 pb-2">
                <div className="px-3.5 pb-1.5 text-[11px] font-semibold text-text-muted uppercase tracking-wider">
                  Recents
                </div>
                {chatSessions.length === 0 ? (
                  <p className="px-3.5 py-1 text-xs text-text-muted/70">No recent chats yet</p>
                ) : (
                  chatSessions.map(session => {
                    const isCurrent = activeChatId === session.id && activeSection === 'chat';
                    return (
                      <div
                        key={session.id}
                        className={cn(
                          'flex items-center gap-2 px-3.5 py-2 rounded-xl cursor-pointer transition-all',
                          isCurrent ? 'bg-surface-overlay text-text-primary' : 'text-text-secondary hover:bg-surface-overlay/70',
                        )}
                        onClick={() => {
                          switchChatSession(session.id);
                          handleNav('chat');
                        }}
                      >
                        <span className="flex-1 text-xs truncate">{session.title}</span>
                        <button
                          onClick={(e) => {
                            e.stopPropagation();
                            deleteChatSession(session.id);
                          }}
                          className="p-1 text-text-muted hover:text-red-400"
                          title="Delete chat"
                        >
                          <Trash2 size={13} />
                        </button>
                      </div>
                    );
                  })
                )}
              </div>
            </nav>

            {/* Footer */}
            <div className="px-3 pb-4 border-t border-border-subtle pt-3 space-y-1">
              <button
                onClick={() => {
                  setMobileMenuOpen(false);
                  useCompanionStore.getState().setAuthModalOpen(true);
                }}
                className="w-full flex items-center gap-3 px-3.5 py-3 min-h-[44px] rounded-xl text-text-primary bg-surface-overlay hover:bg-surface-hover transition-all font-medium cursor-pointer"
              >
                <User size={16} className="text-brand-light" />
                <span className="text-sm font-medium">
                  {isGuest ? 'Create Account / Log In' : 'Account Profile'}
                </span>
              </button>
              <div className="pt-2 px-1 flex items-center justify-center gap-2 text-xs text-text-muted/70">
                <a href="/terms.html" target="_blank" rel="noopener noreferrer" className="hover:text-brand-light transition-colors cursor-pointer bg-transparent border-0 p-0 text-xs text-text-muted/70 inline-block">Terms of Service</a>
                <span>&middot;</span>
                <a href="/privacy.html" target="_blank" rel="noopener noreferrer" className="hover:text-brand-light transition-colors cursor-pointer bg-transparent border-0 p-0 text-xs text-text-muted/70 inline-block">Privacy Policy</a>
              </div>
            </div>
          </motion.aside>
        </>
      )}
    </AnimatePresence>
  );
};

/* ── Exported Sidebar — renders desktop OR mobile version ── */
const Sidebar: React.FC<Props> = (props) => {
  const isMobile = useCompanionStore(s => s.isMobile);

  return (
    <>
      {/* Desktop/Tablet sidebar always rendered (hidden on mobile via CSS) */}
      <DesktopSidebar {...props} />
      {/* Mobile sidebar drawer rendered only on mobile */}
      {isMobile && <MobileSidebarDrawer {...props} />}
    </>
  );
};

export default Sidebar;
