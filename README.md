# Ghostty Tray for macOS

A menu-bar icon for the [Ghostty](https://ghostty.org) terminal on macOS. It is the
macOS counterpart of [ghostty-tray](https://github.com/Natetronn/ghostty-tray)
(KDE Plasma), and uses the same profile format.

| Input        | Action                                                          |
| ------------ | --------------------------------------------------------------- |
| Left click   | Open the selected profile (or toggle the quick terminal)        |
| Middle click | Toggle the quick terminal (or open a Default window)            |
| Scroll       | Switch the selected profile                                     |
| Right click  | Menu: pick profile, open once, left-click action, start at login, profiles folder, quit |

## Install

Requires macOS 13+, Ghostty in `/Applications`, and the Xcode Command Line Tools (`swiftc`).

```sh
./build.sh      # builds and installs ~/Applications/Ghostty Tray.app
open "$HOME/Applications/Ghostty Tray.app"
```

On first run it adds a LaunchAgent so it starts at login. Turn that off with
**Start at Login** in its menu. The first time it controls Ghostty, macOS asks for
Automation permission; allow it.

## Profiles

A profile is a Ghostty config file in `~/.config/ghostty/profiles/`. It is loaded
**on top of** your main config, so it only needs the settings it changes. Optional
header comment:

```ini
# name: Work
font-size = 14
background-opacity = 1.0
```

Examples are in `examples/profiles/` and are copied in on first install when the
folder is empty. The menu reads the folder each time it opens.

A profile runs as its own Ghostty instance (`open -n -a Ghostty --args --config-file=...`),
which exits when its last window closes.

## Quake profile

**Quake (drop-down)** is built in and always listed. Select it and left click toggles
the quick terminal, like a hotkey window. Scroll cycles through it with the other profiles.

## Quick terminal

The tray toggles it through Ghostty's AppleScript interface. If no window exists to
target, it falls back to sending your global hotkey (F12). For that fallback, give
**Ghostty Tray** Accessibility permission, and bind it in your Ghostty config:

```
keybind = global:f12=toggle_quick_terminal
```

## License

MIT
