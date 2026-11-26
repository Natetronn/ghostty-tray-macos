-- Ghostty Quake: show or hide Ghostty's drop-down (quick) terminal.
-- macOS counterpart of ghostty-quake-toggle.desktop on Linux.
try
	tell application "Ghostty" to perform action "toggle_quick_terminal" on (focused terminal of selected tab of front window)
on error
	-- No window to target: borrow a temporary one to deliver the action, then close it.
	try
		tell application "Ghostty"
			set w to new window
			set t to focused terminal of selected tab of w
			perform action "toggle_quick_terminal" on t
			delay 0.3
			try
				close window w
			end try
		end tell
	on error
		-- Last resort: the global hotkey (needs Accessibility permission).
		tell application "System Events" to key code 111
	end try
end try
