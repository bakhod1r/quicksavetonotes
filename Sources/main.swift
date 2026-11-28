import Cocoa
import Carbon
import SwiftUI

var logFile: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/SaveToNotes.log") }

func log(_ s: String) {
    let line = "\(Date()) \(s)\n"
    if isatty(STDOUT_FILENO) == 1 { print(line, terminator: ""); fflush(stdout) }
    let fm = FileManager.default
    let file = logFile
    let dir = file.deletingLastPathComponent()
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    if let size = (try? fm.attributesOfItem(atPath: file.path))?[.size] as? Int, size > 512 * 1024 {
        let old = dir.appendingPathComponent("SaveToNotes.log.1")
        try? fm.removeItem(at: old)
        try? fm.moveItem(at: file, to: old)
    }
    if !fm.fileExists(atPath: file.path) { fm.createFile(atPath: file.path, contents: nil) }
    guard let handle = try? FileHandle(forWritingTo: file) else { return }
    defer { try? handle.close() }
    _ = try? handle.seekToEnd()
    try? handle.write(contentsOf: Data(line.utf8))
}

// blink the menu bar icon, or show a result symbol on it for a moment
func flash(_ symbol: String? = nil) { (NSApp.delegate as? Controller)?.flash(symbol) }

func notify(_ s: String, _ symbol: String = "exclamationmark.circle.fill", _ color: Color = .red) {
    (NSApp.delegate as? Controller)?.show(ToastView(text: s, symbol: symbol, color: color))
}

// saves since the app started, less the undone ones
var savedCount = 0

func currentTemplate(_ defaults: UserDefaults = .standard) -> String {
    let s = defaults.string(forKey: "template") ?? ""
    return s.isEmpty ? "{text}" : s
}

// web address shown in the app's focused window, read through the Accessibility API only
func pageURL(_ pid: pid_t) -> URL? {
    // on the system-wide element this sets the timeout for every request of this process
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.2)
    let deadline = DispatchTime.now() + 0.5
    func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success ? result : nil
    }
    func child(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let v = value(element, attribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    func web(_ v: CFTypeRef?) -> URL? {
        guard let url = (v as? URL) ?? (v as? String).flatMap({ URL(string: $0) }),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }
    func areaURL(_ element: AXUIElement) -> URL? {
        value(element, kAXRoleAttribute) as? String == "AXWebArea" ? web(value(element, kAXURLAttribute)) : nil
    }

    let app = AXUIElementCreateApplication(pid)
    guard let window = child(app, kAXFocusedWindowAttribute) else { return nil }
    if let url = web(value(window, kAXDocumentAttribute)) { return url }

    var element = child(app, kAXFocusedUIElementAttribute)
    var depth = 0
    while let e = element, depth < 50, DispatchTime.now() < deadline {
        if let url = areaURL(e) { return url }
        element = child(e, kAXParentAttribute)
        depth += 1
    }

    var queue = [window]
    var next = 0
    while next < queue.count, next < 500, DispatchTime.now() < deadline {
        let e = queue[next]
        next += 1
        if let url = areaURL(e) { return url }
        queue += value(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    return nil
}

// title or document address of the app's focused window, read through the Accessibility API
func windowText(_ pid: pid_t, _ attribute: String) -> String {
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.2)
    var window: CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute as CFString, &window) == .success,
          let element = window, CFGetTypeID(element) == AXUIElementGetTypeID() else { return "" }
    var text: CFTypeRef?
    AXUIElementCopyAttributeValue(element as! AXUIElement, attribute as CFString, &text)
    return text as? String ?? ""
}

// placeholder values other than the text, read before the shortcut sends anything to the app
func context(for template: String) -> [String: String] {
    let front = NSWorkspace.shared.frontmostApplication
    let now = Date()
    let iso = DateFormatter()
    iso.locale = Locale(identifier: "en_US_POSIX")
    iso.dateFormat = "yyyy-MM-dd HH:mm"
    let weekday = DateFormatter()
    weekday.setLocalizedDateFormatFromTemplate("EEEE")
    var values = [
        "iso": iso.string(from: now),
        "weekday": weekday.string(from: now),
        "app": front?.localizedName ?? "",
        "date": DateFormatter.localizedString(from: now, dateStyle: .medium, timeStyle: .none),
        "time": DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .short),
    ]
    let wantsFile = template.contains("{file}")
    if template.contains("{title}") || wantsFile, let pid = front?.processIdentifier {
        values["title"] = windowText(pid, kAXTitleAttribute)
    }
    if template.contains("{url}") || template.contains("{site}") || wantsFile, let pid = front?.processIdentifier, let url = pageURL(pid) {
        let host = url.host ?? ""
        values["url"] = url.absoluteString
        values["site"] = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
    if wantsFile, let pid = front?.processIdentifier {
        values["file"] = fileName(document: windowText(pid, kAXDocumentAttribute), url: values["url"] ?? "",
                                  title: values["title"] ?? "")
    }
    return values
}

func saveFailed() {
    notify(notesProblem(notesError, otherwise: "Could not save to Notes"))
    flash("xmark.circle.fill")
}

// selection is the text as it was selected, without the date and other template values that change every time
func save(_ text: String, selection: String, page: String = "", source origin: String? = nil) {
    let append = UserDefaults.standard.object(forKey: "append") as? Bool ?? true
    let skip = UserDefaults.standard.object(forKey: "skipDuplicates") as? Bool ?? true
    let entry = fingerprint(selection, page: page)
    var history = UserDefaults.standard.stringArray(forKey: "savedHashes") ?? []
    if skip && history.contains(entry) {
        // when Notes cannot tell, the selection still counts as saved
        let stored = { (key: String) in UserDefaults.standard.string(forKey: key) ?? "" }
        if !append || noteExists(stored("noteID"), folder: stored("folderID")) {
            // denied or unresponsive Notes is reported instead of "Already saved"
            if append && notesError != 0 { saveFailed(); return }
            log("duplicate skipped"); notify("Already saved", "equal.circle.fill", .yellow); flash("equal.circle.fill")
            return
        }
        history = []
    }
    let body = noteHTML(text)
    // a grouped entry gets a heading in a new note and whenever the app or site changes
    let heading = origin.map(headingHTML) ?? ""
    let changed = origin != UserDefaults.standard.string(forKey: "lastSource")
    let q = appleScriptString(heading + body)
    let more = appleScriptString((changed ? heading : "") + body)
    // every branch returns {note id, folder id, "new" or "old", body before, body after}
    var source = """
    tell application "Notes"
        set f to default folder of default account
        set n to make new note at f with properties {body:"\(q)"}
        return {id of n, id of f, "new", "", body of n}
    end tell
    """
    if append {
        let stored = { (key: String) in UserDefaults.standard.string(forKey: key) ?? "" }
        let id = appleScriptString(stored("noteID")), folder = appleScriptString(stored("folderID"))
        // reuse the saved note while it is still in its folder; otherwise start a new one
        source = """
        \(findNoteScript(stored("noteID"), folder: stored("folderID")))
        tell application "Notes"
            -- an error here is reported, never answered with a second note
            if found then
                set n to note id "\(id)"
                set old to body of n
                set body of n to old & "<div><br></div>\(more)"
                return {id of n, "\(folder)", "old", old, body of n}
            end if
            set f to default folder of default account
            set n to make new note at f with properties {body:"<div><h1>SaveToNotes</h1></div>\(q)"}
            return {id of n, id of f, "new", "", body of n}
        end tell
        """
    }
    guard let result = runNotes(source) else { saveFailed(); return }
    if result.count == 5 {
        lastSave = LastSave(noteID: result[0], folderID: result[1], created: result[2] == "new", before: result[3],
                            after: result[4], fingerprint: entry, source: origin,
                            previousSource: UserDefaults.standard.string(forKey: "lastSource"))
        if append {
            UserDefaults.standard.set(result[0], forKey: "noteID")
            UserDefaults.standard.set(result[1], forKey: "folderID")
        }
    }
    UserDefaults.standard.set(remembering(entry, in: history), forKey: "savedHashes")
    if append { UserDefaults.standard.set(origin, forKey: "lastSource") }
    savedCount += 1
    log("saved \(text.count) chars"); notify("Saved to Notes (\(savedCount))", "checkmark", .green); flash("checkmark.circle.fill")
}

// key code that types "c" with Command held in the current layout
func keyCodeForC() -> CGKeyCode {
    let fallback = CGKeyCode(kVK_ANSI_C)
    guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
          let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return fallback }
    let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
    return data.withUnsafeBytes { buffer -> CGKeyCode in
        guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return fallback }
        for code in 0..<128 {
            var deadKeys: UInt32 = 0
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), UInt32((cmdKey >> 8) & 0xFF),
                                        UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                        &deadKeys, chars.count, &length, &chars)
            if status == noErr, length == 1, chars[0] == UniChar(UInt8(ascii: "c")) { return CGKeyCode(code) }
        }
        return fallback
    }
}

// true from the shortcut until the clipboard is restored and the text saved
var capturing = false
// true while the popover is open; captures are ignored then
var uiOpen = false

func capture() {
    guard !capturing else { log("busy, ignored"); return }
    guard !uiOpen else { log("popover open, ignored"); return }
    (NSApp.delegate as? Controller)?.refreshTrust()
    guard AXIsProcessTrusted() else {
        log("no accessibility permission")
        flash("exclamationmark.triangle.fill")
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        return
    }
    capturing = true
    flash()
    // grouped entries have a fixed layout: a heading for the app and site, then the date and the text
    let grouped = UserDefaults.standard.object(forKey: "append") as? Bool ?? true
        && UserDefaults.standard.object(forKey: "groupBySource") as? Bool ?? true
    let template = grouped ? "{date} {time}\n{text}" : currentTemplate()
    let values = context(for: grouped ? "{site} {file}" : template)
    waitForModifiers(until: .now() + 2) { text in
        save(render(template, values.merging(["text": text]) { $1 }), selection: text,
             page: template.contains("{url}") ? values["url"] ?? "" : "",
             source: grouped ? sourceName(values) : nil)
    }
}

// wait until modifiers are released, otherwise the app receives them together with Cmd+C
func waitForModifiers(until deadline: DispatchTime, then done: @escaping (String) -> Void) {
    if CGEventSource.flagsState(.combinedSessionState).intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand]).isEmpty {
        copySelection(then: done)
    } else if DispatchTime.now() < deadline {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { waitForModifiers(until: deadline, then: done) }
    } else {
        log("modifiers still held, cancelled")
        capturing = false
    }
}

// selected text read through Accessibility, which leaves the clipboard untouched; not every app offers it
func selectedText() -> String? {
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.2)
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
          let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID() else { return nil }
    AXUIElementSetMessagingTimeout(element as! AXUIElement, 0.2)
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element as! AXUIElement, kAXSelectedTextAttribute as CFString, &value) == .success,
          let text = value as? String, !text.isEmpty else { return nil }
    return text
}

func copySelection(then done: @escaping (String) -> Void) {
    let pb = NSPasteboard.general
    let keep = UserDefaults.standard.bool(forKey: "keepInClipboard")
    if !keep, let text = selectedText() {
        done(text)
        capturing = false
        return
    }
    let backup: [NSPasteboardItem] = (pb.pasteboardItems ?? []).map { item in
        let copy = NSPasteboardItem()
        for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
        return copy
    }
    let before = pb.changeCount
    let src = CGEventSource(stateID: .hidSystemState)
    let key = keyCodeForC()
    if key != CGKeyCode(kVK_ANSI_C) { log("key code for c: \(key)") }
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down)
        e?.flags = .maskCommand
        e?.post(tap: .cghidEventTap)
    }
    func poll(_ n: Int) {
        if pb.changeCount != before {
            let text = pb.string(forType: .string) ?? ""
            if !keep { pb.clearContents(); pb.writeObjects(backup) }
            if !text.isEmpty { done(text) }
            capturing = false
        } else if n > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { poll(n - 1) }
        } else {
            log("nothing selected")
            flash("xmark.circle.fill")
            capturing = false
        }
    }
    poll(20)
}

enum Shortcut: String, CaseIterable {
    case doubleShift, doubleCommand, doubleOption, doubleControl, controlI, custom

    var title: String {
        switch self {
        case .doubleShift: return "Double ⇧ Shift"
        case .doubleCommand: return "Double ⌘ Command"
        case .doubleOption: return "Double ⌥ Option"
        case .doubleControl: return "Double ⌃ Control"
        case .controlI: return "⌃I"
        case .custom: return "Custom"
        }
    }

    // modifier flag and left/right key codes for the double-tap shortcuts
    var tap: (flag: NSEvent.ModifierFlags, keys: [Int])? {
        switch self {
        case .doubleShift: return (.shift, [kVK_Shift, kVK_RightShift])
        case .doubleCommand: return (.command, [kVK_Command, kVK_RightCommand])
        case .doubleOption: return (.option, [kVK_Option, kVK_RightOption])
        case .doubleControl: return (.control, [kVK_Control, kVK_RightControl])
        case .controlI, .custom: return nil
        }
    }
}

// takes the next key combination while the shortcut is being recorded
final class Recorder: NSTextField {
    var onRecord: (((code: Int, modifiers: Int, label: String)?) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func performKeyEquivalent(with e: NSEvent) -> Bool { record(e) }

    override func keyDown(with e: NSEvent) { if !record(e) { super.keyDown(with: e) } }

    private func record(_ e: NSEvent) -> Bool {
        let flags = e.modifierFlags.intersection([.control, .option, .shift, .command])
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                            kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        let function = functionKeys.firstIndex(of: Int(e.keyCode))
        // plain keys and Shift alone would take over normal typing; Return and Escape still save and cancel
        guard function != nil || !flags.isDisjoint(with: [.control, .option, .command]) else { return false }
        // the app itself sends Command-C to copy the selection
        if flags == .command && Int(e.keyCode) == Int(keyCodeForC()) {
            stringValue = ""; onRecord?(nil); return true
        }
        var modifiers = 0, label = ""
        for (flag, carbon, symbol) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
                                       (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")] where flags.contains(flag) {
            modifiers |= carbon; label += symbol
        }
        let names = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "⎋",
                     kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓"]
        label += function.map { "F\($0 + 1)" } ?? names[Int(e.keyCode)]
            ?? e.charactersIgnoringModifiers?.uppercased() ?? "key \(e.keyCode)"
        stringValue = label
        onRecord?((Int(e.keyCode), modifiers, label))
        return true
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var icon: NSImage?
    private var blink: Timer?
    private var monitor: Any?
    private var hotKey: EventHotKeyRef?
    private var undoHotKey: EventHotKeyRef?
    private var doubleTap = DoubleTap()
    private let model = AppModel()
    private let popover = NSPopover()
    private let toast = Toast()
    // watches for clicks in other apps while the popover is open
    private var outsideClicks: Any?
    // the app to return to when the popover closes
    private var previous: NSRunningApplication?

    // the app icon, or a warning while Accessibility access is missing
    private var idleImage: NSImage? {
        model.trusted ? icon : NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "SaveToNotes: Accessibility access is missing")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = Bundle.main.image(forResource: "menubar")
        icon?.size = NSSize(width: 18, height: 18)
        icon?.isTemplate = true
        icon?.accessibilityDescription = "SaveToNotes"
        self.icon = icon ?? NSImage(systemSymbolName: "note.text.badge.plus", accessibilityDescription: "SaveToNotes")
        NSApp.mainMenu = editMenu()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(clicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        refreshTrust()

        model.shortcutChanged = { [weak self] in self?.apply() }
        model.open = { [weak self] url in
            // the opened app takes the focus
            self?.previous = nil
            self?.popover.close()
            NSWorkspace.shared.open(url)
        }
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentSize = NSSize(width: 420, height: 580)

        // .transient alone misses a switch to another Space or app in a menu bar app
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.dismiss()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.dismiss()
        }

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            if id.id == 3 { log("undo hotkey"); (NSApp.delegate as? Controller)?.undo() }
            else { log("hotkey"); capture() }
            return noErr
        }, 1, &spec, nil, nil)

        log("started \(model.shortcut.rawValue), trusted \(model.trusted)")
        apply()
        if !model.trusted {
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            // start listening as soon as access is granted, without a restart
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                if AXIsProcessTrusted() { timer.invalidate(); log("access granted"); self?.refreshTrust(); self?.apply() }
            }
        }
    }

    func refreshTrust() {
        model.trusted = AXIsProcessTrusted()
        statusItem.button?.toolTip = model.trusted ? "SaveToNotes" : "SaveToNotes: Accessibility access is missing"
        if blink?.isValid != true { statusItem.button?.image = idleImage }
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if popover.isShown {
            popover.close()
        } else {
            showPopover()
        }
    }

    private func showMenu() {
        let wasShown = popover.isShown
        let menu = NSMenu()
        for (title, action, key) in [("Save Selection", #selector(saveSelection), ""),
                                     ("Settings…", #selector(openSettings), ","), ("Quit SaveToNotes", #selector(quit), "q")] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
        }
        // attached only for this click, so that a left click keeps opening the popover
        statusItem.menu = menu
        popover.close()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
        if wasShown { restoreFocus() }
    }

    // after the menu has closed
    @objc private func openSettings() {
        DispatchQueue.main.async { [weak self] in self?.showPopover() }
    }

    private func showPopover() {
        // taking the focus now would send the copy keys to this app
        guard !capturing else { log("busy, ignored"); return }
        guard !popover.isShown, let button = statusItem.button else { return }
        let front = NSWorkspace.shared.frontmostApplication
        if front != NSRunningApplication.current { previous = front }
        refreshTrust()
        if !model.trusted { model.tab = .general }
        model.reload()
        uiOpen = true
        // the views exist only while the popover is open, which keeps the idle memory low
        popover.contentViewController = NSHostingController(rootView: SettingsView(model: model))
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        uiOpen = popover.isShown
        // only events of other apps arrive here, so clicks inside the popover do not close it
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.dismiss()
        }
    }

    // the user moved on, so the focus is not given back to the earlier app
    private func dismiss() {
        guard popover.isShown else { return }
        previous = nil
        popover.close()
    }

    func popoverDidClose(_ notification: Notification) {
        if let monitor = outsideClicks { NSEvent.removeMonitor(monitor); outsideClicks = nil }
        uiOpen = false
        model.stopRecording()
        popover.contentViewController = nil
        restoreFocus()
    }

    // later, so that an app the user clicked on has become frontmost and keeps the focus
    private func restoreFocus() {
        DispatchQueue.main.async { [weak self] in
            // not while the status menu is open, which activating another app would close
            guard let self = self, !self.popover.isShown, self.statusItem.menu == nil,
                  NSWorkspace.shared.frontmostApplication == NSRunningApplication.current else { return }
            self.reactivate()
        }
    }

    private func reactivate() {
        guard let app = previous, !app.isTerminated else { return }
        if #available(macOS 14.0, *) { NSApp.yieldActivation(to: app) }
        app.activate(options: [])
    }

    @objc private func saveSelection() {
        popover.close()
        if NSWorkspace.shared.frontmostApplication == NSRunningApplication.current { reactivate() }
        captureWhenInactive(until: .now() + 1)
    }

    // waits for the other app to be frontmost again, otherwise there is no selection to read
    private func captureWhenInactive(until deadline: DispatchTime) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            if NSWorkspace.shared.frontmostApplication != NSRunningApplication.current { capture() }
            else if DispatchTime.now() < deadline { self?.captureWhenInactive(until: deadline) }
            else { log("no app to save from"); self?.flash("xmark.circle.fill") }
        }
    }

    // never visible in an accessory app, but needed for the editing keys in the template editor
    private func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }

    // swaps images, because the menu bar does not show layer animations
    func flash(_ symbol: String?) {
        guard statusItem.button != nil else { return }
        let name = symbol ?? "bolt.fill"
        let color: NSColor = symbol == nil || name.hasPrefix("equal") ? .systemYellow : name.hasPrefix("checkmark") ? .systemGreen : .systemRed
        let mark = NSImage(systemSymbolName: name, accessibilityDescription: "SaveToNotes")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [.white, color])
                .applying(.init(pointSize: 16, weight: .bold)))
        // the bolt has a single layer, so it takes the first palette color
        var image = symbol == nil ? NSImage(systemSymbolName: name, accessibilityDescription: "SaveToNotes")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [color])
                .applying(.init(pointSize: 16, weight: .bold))) : mark
        image?.isTemplate = false
        // success keeps the app icon and adds a badge
        let success = name.hasPrefix("checkmark")
        if success, let icon = icon { image = badged(icon) }
        blink?.invalidate()
        var frame = 0
        statusItem.button?.image = image
        blink = Timer(timeInterval: 0.2, repeats: true) { [weak self] timer in
            frame += 1
            // on, off, on, off, on, then stay on before going back to the app icon
            if frame >= 10 { timer.invalidate() }
            self?.statusItem.button?.image = frame >= 10 || (!success && (frame == 1 || frame == 3)) ? self?.idleImage : image
        }
        RunLoop.main.add(blink!, forMode: .common)
    }

    func show(_ view: ToastView) {
        guard let button = statusItem.button, let window = button.window else { return }
        toast.show(view, below: window.convertToScreen(button.convert(button.bounds, to: nil)))
    }

    func undo() {
        guard !capturing, !uiOpen else { log("busy, ignored"); return }
        let undone = lastSave?.undone == false
        let message = undoLastSave()
        let ok = undone && lastSave?.undone == true
        if ok { notify(message, "arrow.uturn.backward", .green) } else { notify(message) }
        flash(ok ? "checkmark.circle.fill" : "xmark.circle.fill")
    }

    private func apply() {
        if let monitor = monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        if let hotKey = hotKey { UnregisterEventHotKey(hotKey); self.hotKey = nil }
        if let key = undoHotKey { UnregisterEventHotKey(key); undoHotKey = nil }
        doubleTap.reset()
        // nothing listens while a new shortcut is being recorded
        guard !model.recording else { return }

        if let key = model.undoKey {
            let status = RegisterEventHotKey(UInt32(key.code), UInt32(key.modifiers), EventHotKeyID(signature: 0x53544E31, id: 3), GetApplicationEventTarget(), 0, &undoHotKey)
            log("undo register status \(status)")
        }

        let shortcut = model.shortcut
        if shortcut.tap != nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] e in
                self?.handle(e)
            }
        } else {
            var code = kVK_ANSI_I, modifiers = controlKey
            if shortcut == .custom {
                (code, modifiers) = model.hotKey
            }
            let status = RegisterEventHotKey(UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x53544E31, id: 1), GetApplicationEventTarget(), 0, &hotKey)
            log("register status \(status)")
        }
    }

    private func handle(_ e: NSEvent) {
        guard let tap = model.shortcut.tap else { return }
        // key code and flags are read only for flagsChanged events, the others just reset
        if doubleTap.handle(flagsChanged: e.type == .flagsChanged, keyCode: Int(e.keyCode), modifiers: e.modifierFlags,
                            time: e.timestamp, flag: tap.flag, keys: tap.keys) {
            log("double tap"); capture()
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

// a second copy would save every selection twice
if let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id)
    .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
    log("already running")
    exit(0)
}

let app = NSApplication.shared
let controller = Controller()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
