# Floating sidebar

The same shortcuts work in both the Noctalia and standalone Niri sessions.
Press `Mod+Shift+/` to see them in the Niri hotkey overlay.

| Shortcut                          | Action                                                                       |
| --------------------------------- | ---------------------------------------------------------------------------- |
| `Mod+B`                           | Add the focused window, or return it to its previous floating or tiled state |
| `Mod+Shift+B`                     | Hide or show the stack                                                       |
| `Mod+Ctrl+B` / `Mod+Ctrl+Shift+B` | Focus the next / previous sidebar window                                     |
| `Mod+Alt+B`                       | Reverse stack order                                                          |
| `Mod+Alt+Shift+B`                 | Restore the stack positions after moving a window                            |

On i3bar-river, the **Sidebar** block sits next to **Apps**. Left-click it to
hide or show the stack. Right-click it to add or return the focused window.
The label shows when the stack is hidden, including after a keyboard shortcut.

Windows stay on their original workspace, even on a multi-monitor desktop.
Focus cycling can jump to a sidebar window on another workspace. A focused
window in a hidden stack slides fully into view; unfocused windows leave a
75-pixel strip. Geometry uses logical pixels, with room for three default-sized
windows on the 1080p outputs. Use windows that fit the sidebar; some applications
enforce a larger minimum size. No windows are added automatically.

Edit [config.toml](config.toml) to change geometry or interaction. The wrapper
uses this file for both the shortcuts and the `niri-sidebar.service` listener
without touching existing config files. The listener restacks windows when a
sidebar window closes. Window state survives a listener restart but is scoped
to the current compositor socket, so a new session starts with an empty stack.

Check the listener with `journalctl --user -u niri-sidebar.service -b`.
