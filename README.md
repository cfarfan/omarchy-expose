<div align="center">

# 🪟 omarchy-expose

**Mission Control and App Exposé for Omarchy: every open window as a live thumbnail, on one screen.**

*A macOS-style window overview for [Omarchy](https://omarchy.org/) (Arch Linux + Hyprland), built into the Omarchy shell.*

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![QML](https://img.shields.io/badge/Built%20with-QML-41CD52.svg?logo=qt&logoColor=white)](Expose.qml)
[![Wayland](https://img.shields.io/badge/Wayland-Hyprland-58E1FF.svg)](https://hypr.land/)
[![Omarchy](https://img.shields.io/badge/Omarchy-Shell%20Plugin-7D82D9.svg)](https://omarchy.org/)

</div>

---

## ✨ Why `omarchy-expose`?

Alt+Tab walks through windows one at a time, and only on the current workspace. With a dozen
windows spread over workspaces and monitors, you want to *see* them and pick one.
`omarchy-expose` puts them all on one screen:

- **🎞️ Live thumbnails** — every window is a live capture, including windows on other workspaces
  and monitors, each tagged with its workspace.
- **🗂️ Four views** — all windows, only the focused app's windows (App Exposé), only the current
  workspace, or Mission Control: the current workspace under a strip of the monitor's Spaces, each
  a miniature of its windows. Click a Space to go there, or `+` to open a new one.
- **⌨️ Keyboard first** — arrows or Tab to move, Enter to switch, Esc to leave. Windows are ordered
  most recently used first, so open + Enter takes you back to the previous window.
- **🔎 Type to filter** — start typing an app name or window title and the grid narrows.
- **🖱️ Mouse friendly** — click a window to switch to it, middle-click to close it.
- **🔑 Key bindings included** — enabling the plugin sets up its shortcuts; nothing is written to
  your Hyprland config.
- **🪶 Nothing extra to install** — no packages, no daemon. It runs inside the Omarchy shell and
  does nothing while closed.

```
┌──────────────────────────────────────────────────────────────┐
│          Type to filter · arrows to move · Enter to switch   │
│                                                              │
│   ┌─2──────────────┐  ┏━2━━━━━━━━━━━━━━┓  ┌─5────────┐       │
│   │                │  ┃                ┃  │          │       │
│   │    browser     │  ┃    terminal    ┃  │   chat   │       │
│   │                │  ┃                ┃  │          │       │
│   └────────────────┘  ┗━━━━━━━━━━━━━━━━┛  └──────────┘       │
│   ┌─3──────────────────────┐  ┌─1──────────────┐             │
│   │         editor         │  │     files      │             │
│   └────────────────────────┘  └────────────────┘             │
└──────────────────────────────────────────────────────────────┘
```

## 📦 Install

One command:

```bash
omarchy plugin add https://github.com/cfarfan/omarchy-expose.git --enable
```

### Requirements

| Requirement | Notes |
|---|---|
| [Omarchy](https://omarchy.org/) with the Quickshell-based shell | Provides the overlay, theme and plugin loader |
| Hyprland | Window list, live capture and focus switching |
| `jq` | Preinstalled on Omarchy; used to read existing key bindings |

## 🚀 Usage

### Key bindings

Enabling the plugin adds two bindings:

| Keys | Action |
|---|---|
| `Super + Ctrl + Up` | Exposé: all windows |
| `Super + Ctrl + Down` | App Exposé: the focused app's windows |

Press the same keys again to close the overview.

- **Move one** — bind it yourself in `~/.config/hypr/bindings.lua` with the same description, and
  the default is skipped:
  ```lua
  o.bind("SUPER + F3", "Exposé", [[omarchy-shell shell toggle cfarfan.expose '{}']])
  o.bind("SUPER + F4", "App Exposé", [[omarchy-shell shell toggle cfarfan.expose '{"mode":"app"}']])
  ```
- **Turn both off** — `touch ~/.config/omarchy/expose-keys.off`, then `hyprctl reload`.
- A default is also skipped when its keys are already bound to something else.

### Inside the overview

| Key | Action |
|---|---|
| Arrows, Tab, Shift+Tab | Move the selection |
| Enter or click | Switch to the window |
| Any text | Filter by app or title |
| Delete or middle click | Close the window |
| Esc | Clear the filter, then close the overview |

### Commands

Useful for a mouse button, a script, or a custom binding:

| View | Command |
|---|---|
| All windows | `omarchy-shell shell toggle cfarfan.expose '{}'` |
| Focused app's windows | `omarchy-shell shell toggle cfarfan.expose '{"mode":"app"}'` |
| Current workspace | `omarchy-shell shell toggle cfarfan.expose '{"mode":"workspace"}'` |
| Mission Control: this workspace under a strip of the monitor's Spaces | `omarchy-shell shell toggle cfarfan.expose '{"mode":"spaces"}'` |

## 🔧 How it works

```
 Super+Ctrl+Up ──► omarchy-shell shell toggle cfarfan.expose
                              │
                              ▼
                 Expose.qml (fullscreen overlay on the focused monitor)
                   ├─ window list      Quickshell.Hyprland toplevels
                   ├─ thumbnails       ScreencopyView per window (Hyprland toplevel export)
                   ├─ grid             ExposeLayout.js (largest equal-height rows that fit)
                   └─ switch / close   foreign-toplevel activate / close
```

- **`Expose.qml`** — the overlay. Captures run only while it is open.
- **`ExposeLayout.js`** — pure layout maths: thumbnails keep their window's aspect ratio, share one
  height, and the row count is whichever makes them largest.
- **`Service.qml` + `bin/bind-keys`** — adds the default key bindings to the running Hyprland with
  `hyprctl eval` when the shell starts and after each config reload, because a reload drops
  bindings that are not in the config files.

## 📝 Notes

- The overview opens on the focused monitor and shows windows from all of them.
- While it is open it takes the keyboard, like the launcher does.
- Switching to a window on another workspace moves you to that workspace.

## 🗑️ Uninstall

```bash
omarchy plugin remove cfarfan.expose
hyprctl reload   # drops the key bindings
```

## 📄 License

[MIT](LICENSE)
