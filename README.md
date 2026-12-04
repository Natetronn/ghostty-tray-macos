# Ghostty Tray for macOS

A menu-bar icon for the [Ghostty](https://ghostty.org) terminal on macOS. It is the
macOS counterpart of [ghostty-tray](https://github.com/natetronn/ghostty-tray)
(KDE Plasma), and uses the same profile format.

| Input        | Action                                                          |
| ------------ | --------------------------------------------------------------- |
| Left click   | Open the selected profile (or toggle the quick terminal)        |
| Middle click | Toggle the quick terminal (or open a Default window)            |
| Scroll       | Switch the selected profile                                     |
| Right click  | Menu: pick profile, open once, left-click action, icon, start at login, profiles folder, quit |

## Install

Requires macOS 13+, Ghostty in `/Applications`, and the Xcode Command Line Tools (`swiftc`).

```sh
./build.sh      # builds and installs Ghostty Tray.app and Ghostty Quake.app to /Applications
open "/Applications/Ghostty Tray.app"
```

On first run it adds a LaunchAgent so it starts at login. Turn that off with
**Start at Login** in its menu. The first time it controls Ghostty, macOS asks for
Automation permission; allow it.

The icon is Ghostty's own, read from your installed Ghostty at runtime and build
time. Choose **Icon → Monochrome** in the menu for a plain terminal symbol.

## Profiles

A profile is a Ghostty config file in `~/.config/ghostty/profiles/`. It is loaded
**on top of** your main config, so it only needs the settings it changes. Optional
header comments:

```ini
# name: Work
# toggle: false
font-size = 14
background-opacity = 1.0
```

Examples are in `examples/profiles/` and are copied in on first install when the
folder is empty. The menu reads the folder each time it opens.

A profile runs as its own Ghostty instance (`open -n -a Ghostty --args --config-file=...`),
which exits when its last window closes.

### Toggle profiles

Add `# toggle: true` and the profile behaves like a hotkey window: the first click
starts it, later clicks hide it or bring it back. `examples/profiles/quake-tabs.ghostty`
is a top-anchored window with native tabs.

Ghostty's built-in quick terminal has no titlebar, so it cannot show tabs. A toggle
profile is the way to get a drop-down style window **with** tabs.

## Quake (drop-down)

**Quake (drop-down)** is built in and always listed. Select it and left click toggles
Ghostty's quick terminal. Scroll cycles through it with the other profiles.

## Quick terminal hotkey

The tray toggles the quick terminal through Ghostty's AppleScript interface. If no
window exists to target, it sends your global hotkey instead, which needs
**Accessibility** permission for Ghostty Tray. Bind the hotkey in your Ghostty config:

```
keybind = global:ctrl+backquote=toggle_quick_terminal
```

Without Accessibility permission it borrows a temporary window for a moment instead.

Some keyboards send F12 as a media key unless `fn` is held. Use a hotkey that does
not depend on it, such as the one above.

## Unusual keys

Some keyboards send keys macOS cannot see. For example, the settings key on an HP
keyboard sends Cmd+F21, and macOS has no key code for F21, so Ghostty never gets it.
Remap it to a key macOS does support, then bind that in Ghostty:

```sh
hidutil property --matching '{"VendorID":1266}' --set \
  '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x700000070,"HIDKeyboardModifierMappingDst":0x70000006E}]}'
```

```
keybind = global:super+f19=toggle_quick_terminal
```

`hidutil` remaps last until reboot; run it from a LaunchAgent to keep it. Toggle profiles
run as their own Ghostty instance, so `unbind` your global hotkeys in them, as
`examples/profiles/quake-tabs.ghostty` does.

## Ghostty Quake.app

`build.sh` also installs **Ghostty Quake.app**, a tiny launcher that toggles the quick
terminal. Put it in the Dock, start it from Spotlight or Alfred, or bind a key to it.
It is the counterpart of the `ghostty-quake` launcher on Linux.

## Permissions

| Permission    | Used for                                                       |
| ------------- | -------------------------------------------------------------- |
| Automation    | Telling Ghostty to open a window or toggle the quick terminal  |
| Accessibility | Optional. Sending the global hotkey when no window exists      |

The app is ad-hoc signed, so macOS may ask again after each rebuild. If a permission
looks enabled but does nothing, remove the entry and add the app again.

## Troubleshooting

Left clicks and AppleScript errors are logged to `~/Library/Logs/ghostty-tray.log`.

## License

MIT
