import AppKit
import ApplicationServices

// Ghostty Tray (macOS): menu-bar launcher for Ghostty with profiles and a
// quick terminal toggle. Profile format matches the Linux ghostty-tray:
// files in ~/.config/ghostty/profiles/, loaded on top of the main config.
// Optional header comment:  # name: Work

let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
let profilesDir = home.appendingPathComponent(".config/ghostty/profiles")
let configFile = home.appendingPathComponent(".config/ghostty/config.ghostty")
let launchAgent = home.appendingPathComponent("Library/LaunchAgents/dev.ghostty-tray.mac.plist")
let defaults = UserDefaults.standard
let ghosttyPath = "/Applications/Ghostty.app"
let ghosttyBundleID = "com.mitchellh.ghostty"

let quakeID = "__quake__"

struct Profile {
    let url: URL
    let name: String
    var file: String { url.lastPathComponent }
}

func loadProfiles() -> [Profile] {
    let files = (try? fm.contentsOfDirectory(at: profilesDir, includingPropertiesForKeys: nil)) ?? []
    return files
        .filter { !$0.lastPathComponent.hasPrefix(".") && !$0.hasDirectoryPath }
        .sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
        .map { url in
            var name = url.deletingPathExtension().lastPathComponent
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                for line in text.split(separator: "\n", omittingEmptySubsequences: true).prefix(10) {
                    let l = line.trimmingCharacters(in: .whitespaces)
                    if l.lowercased().hasPrefix("# name:") {
                        name = String(l.dropFirst(7)).trimmingCharacters(in: .whitespaces)
                        break
                    }
                }
            }
            return Profile(url: url, name: name)
        }
}

let logURL = home.appendingPathComponent("Library/Logs/ghostty-tray.log")

func log(_ msg: String) {
    let line = "\(Date()) \(msg)\n"
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
    } else {
        try? line.write(to: logURL, atomically: true, encoding: .utf8)
    }
}

@discardableResult
func osa(_ source: String) -> String? {
    var err: NSDictionary?
    let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
    if let err = err {
        log("AppleScript failed: \(err[NSAppleScript.errorNumber] ?? "?") \(err[NSAppleScript.errorMessage] ?? "")")
        return nil
    }
    return result?.stringValue ?? ""
}

var ghosttyRunning: Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: ghosttyBundleID).isEmpty
}

func openDefaultWindow() {
    if ghosttyRunning {
        if osa("tell application \"Ghostty\"\nactivate\nnew window\nend tell") == nil {
            // No Automation permission: at least bring Ghostty forward.
            NSWorkspace.shared.open(URL(fileURLWithPath: ghosttyPath))
        }
    } else {
        NSWorkspace.shared.open(URL(fileURLWithPath: ghosttyPath))
    }
}

// A profile is a config overlay, so it runs as its own Ghostty instance.
// It exits when its last window closes and does not fight over the F12 hotkey.
func openProfile(_ p: Profile) {
    let t = Process()
    t.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    t.arguments = ["-n", "-a", ghosttyPath, "--args",
                   "--config-file=\(p.url.path)",
                   "--quit-after-last-window-closed=true",
                   "--keybind=f12=unbind"]
    try? t.run()
}

func postF12() {
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard AXIsProcessTrustedWithOptions(opts) else { return }
    for down in [true, false] {
        CGEvent(keyboardEventSource: nil, virtualKey: 111, keyDown: down)?.post(tap: .cghidEventTap)
    }
}

func toggleQuickTerminal() {
    let script = "tell application \"Ghostty\" to perform action \"toggle_quick_terminal\" on (focused terminal of selected tab of front window)"
    if ghosttyRunning, osa(script) != nil { return }
    // No window to target. With Accessibility permission, send the global hotkey
    // (no window flash); otherwise fall back to a temporary window below.
    if ghosttyRunning, AXIsProcessTrusted() {
        for down in [true, false] {
            CGEvent(keyboardEventSource: nil, virtualKey: 111, keyDown: down)?.post(tap: .cghidEventTap)
        }
        return
    }
    // No window to target: borrow a temporary one to deliver the action, then close it.
    let viaTempWindow = """
    tell application "Ghostty"
        set w to new window
        set t to focused terminal of selected tab of w
        perform action "toggle_quick_terminal" on t
        delay 0.3
        try
            close t
        end try
    end tell
    """
    if osa(viaTempWindow) != nil { return }
    // No window to target (or Ghostty not running): launch it, then use the global hotkey.
    if !ghosttyRunning {
        NSWorkspace.shared.open(URL(fileURLWithPath: ghosttyPath))
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { postF12() }
    } else {
        postF12()
    }
}

final class Tray: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    var scrollAccum: CGFloat = 0

    var selectedFile: String {
        get { defaults.string(forKey: "selected") ?? "" }
        set { defaults.set(newValue, forKey: "selected") }
    }
    var leftAction: String {
        get { defaults.string(forKey: "leftAction") ?? "profile" }
        set { defaults.set(newValue, forKey: "leftAction") }
    }
    var startAtLogin: Bool { fm.fileExists(atPath: launchAgent.path) }

    func start() {
        try? fm.createDirectory(at: profilesDir, withIntermediateDirectories: true)
        if let b = item.button {
            b.target = self
            b.action = #selector(clicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp, .otherMouseUp])
        }
        applyIcon()
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            if let self = self, e.window != nil, e.window == self.item.button?.window { self.scroll(e) }
            return e
        }
        if !defaults.bool(forKey: "autostartInit") {
            defaults.set(true, forKey: "autostartInit")
            setStartAtLogin(true)
        }
        refreshTooltip()
    }

    var selectedProfile: Profile? { loadProfiles().first { $0.file == selectedFile } }

    @objc func clicked(_ sender: Any?) {
        guard let e = NSApp.currentEvent else { return }
        switch e.type {
        case .rightMouseUp: showMenu()
        case .otherMouseUp: middleClick()
        default: e.modifierFlags.contains(.control) ? showMenu() : leftClick()
        }
    }

    func scroll(_ e: NSEvent) {
        scrollAccum += e.scrollingDeltaY
        if abs(scrollAccum) >= 6 {
            cycle(scrollAccum > 0 ? -1 : 1)
            scrollAccum = 0
        }
    }

    var iconStyle: String {
        get { defaults.string(forKey: "iconStyle") ?? "color" }
        set { defaults.set(newValue, forKey: "iconStyle") }
    }

    func applyIcon() {
        guard let b = item.button else { return }
        if iconStyle == "color", fm.fileExists(atPath: ghosttyPath) {
            let img = NSWorkspace.shared.icon(forFile: ghosttyPath)
            img.size = NSSize(width: 18, height: 18)
            img.isTemplate = false
            b.image = img
        } else {
            let img = NSImage(systemSymbolName: "terminal", accessibilityDescription: "Ghostty")
            img?.isTemplate = true
            b.image = img
            if img == nil { b.title = "G" }
        }
    }

    func refreshTooltip() {
        item.button?.toolTip = "Ghostty Tray — " + (selectedFile == quakeID ? "Quake" : (selectedProfile?.name ?? "Default"))
    }

    func openSelected() {
        if selectedFile == quakeID { toggleQuickTerminal(); return }
        if let p = selectedProfile { openProfile(p) } else { openDefaultWindow() }
    }

    func leftClick() { log("left click, selected='\(selectedFile)'"); leftAction == "quick" ? toggleQuickTerminal() : openSelected() }
    func middleClick() { leftAction == "quick" ? openSelected() : toggleQuickTerminal() }

    func cycle(_ step: Int) {
        let names = ["", quakeID] + loadProfiles().map { $0.file }
        guard names.count > 1 else { return }
        let i = names.firstIndex(of: selectedFile) ?? 0
        selectedFile = names[(i + step + names.count) % names.count]
        refreshTooltip()
    }

    func setStartAtLogin(_ on: Bool) {
        if on {
            let exe = Bundle.main.executablePath ?? ""
            let plist: [String: Any] = [
                "Label": "dev.ghostty-tray.mac",
                "ProgramArguments": [exe],
                "RunAtLoad": true,
                "ProcessType": "Interactive",
            ]
            try? fm.createDirectory(at: launchAgent.deletingLastPathComponent(), withIntermediateDirectories: true)
            (plist as NSDictionary).write(to: launchAgent, atomically: true)
        } else {
            try? fm.removeItem(at: launchAgent)
        }
    }

    func showMenu() {
        let profiles = loadProfiles()
        let menu = NSMenu()

        let header = NSMenuItem(title: "Ghostty Tray", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        func add(_ title: String, _ action: Selector, _ rep: Any? = nil, checked: Bool = false, to m: NSMenu) {
            let mi = NSMenuItem(title: title, action: action, keyEquivalent: "")
            mi.target = self
            mi.representedObject = rep
            mi.state = checked ? .on : .off
            m.addItem(mi)
        }

        let sel = menu.addItem(withTitle: "Profile", action: nil, keyEquivalent: "")
        sel.isEnabled = false
        add("Default", #selector(pickProfile(_:)), "", checked: selectedFile.isEmpty, to: menu)
        add("Quake (drop-down)", #selector(pickProfile(_:)), quakeID, checked: selectedFile == quakeID, to: menu)
        for p in profiles {
            add(p.name, #selector(pickProfile(_:)), p.file, checked: p.file == selectedFile, to: menu)
        }

        menu.addItem(.separator())
        let once = NSMenuItem(title: "Open Once With", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        add("Default", #selector(openOnce(_:)), "", to: sub)
        add("Quake (drop-down)", #selector(openOnce(_:)), quakeID, to: sub)
        for p in profiles { add(p.name, #selector(openOnce(_:)), p.file, to: sub) }
        once.submenu = sub
        menu.addItem(once)

        add("Toggle Quick Terminal", #selector(doToggle), to: menu)
        add("New Window", #selector(doNewWindow), to: menu)

        menu.addItem(.separator())
        let lc = NSMenuItem(title: "Left Click", action: nil, keyEquivalent: "")
        let lcSub = NSMenu()
        add("Opens Selected Profile", #selector(setLeft(_:)), "profile", checked: leftAction == "profile", to: lcSub)
        add("Toggles Quick Terminal", #selector(setLeft(_:)), "quick", checked: leftAction == "quick", to: lcSub)
        lc.submenu = lcSub
        menu.addItem(lc)
        let ic = NSMenuItem(title: "Icon", action: nil, keyEquivalent: "")
        let icSub = NSMenu()
        add("Ghostty Logo", #selector(setIcon(_:)), "color", checked: iconStyle == "color", to: icSub)
        add("Monochrome", #selector(setIcon(_:)), "mono", checked: iconStyle == "mono", to: icSub)
        ic.submenu = icSub
        menu.addItem(ic)
        add("Start at Login", #selector(toggleLogin), checked: startAtLogin, to: menu)

        menu.addItem(.separator())
        add("Open Profiles Folder", #selector(openFolder), to: menu)
        add("Show Config in Finder", #selector(showConfig), to: menu)
        menu.addItem(.separator())
        add("Quit", #selector(quit), to: menu)

        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc func pickProfile(_ s: NSMenuItem) { selectedFile = (s.representedObject as? String) ?? ""; refreshTooltip() }
    @objc func openOnce(_ s: NSMenuItem) {
        let f = (s.representedObject as? String) ?? ""
        if f == quakeID { toggleQuickTerminal(); return }
        if let p = loadProfiles().first(where: { $0.file == f }) { openProfile(p) } else { openDefaultWindow() }
    }
    @objc func doToggle() { toggleQuickTerminal() }
    @objc func doNewWindow() { openDefaultWindow() }
    @objc func setLeft(_ s: NSMenuItem) { leftAction = (s.representedObject as? String) ?? "profile" }
    @objc func setIcon(_ s: NSMenuItem) { iconStyle = (s.representedObject as? String) ?? "color"; applyIcon() }
    @objc func toggleLogin() { setStartAtLogin(!startAtLogin) }
    @objc func openFolder() { NSWorkspace.shared.open(profilesDir) }
    @objc func showConfig() { NSWorkspace.shared.activateFileViewerSelecting([configFile]) }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let tray = Tray()
tray.start()
app.run()
