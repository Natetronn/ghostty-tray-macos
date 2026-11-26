-- Ghostty Quake: show or hide Ghostty's drop-down (quick) terminal.
-- macOS counterpart of ghostty-quake-toggle.desktop on Linux.
try
	tell application "Ghostty" to perform action "toggle_quick_terminal" on (focused terminal of selected tab of front window)
on error
	-- No window to target yet: start Ghostty, then use the global hotkey (F12).
	tell application "Ghostty" to activate
	delay 1.5
	tell application "System Events" to key code 111
end try
