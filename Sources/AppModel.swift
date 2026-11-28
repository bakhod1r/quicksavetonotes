// state behind the popover, stored under the same UserDefaults keys that the app reads
import Cocoa
import Carbon

enum Tab { case general, template, about }

private func notesAllowed() -> Bool {
    let notes = NSAppleEventDescriptor(bundleIdentifier: "com.apple.Notes")
    guard let target = notes.aeDesc else { return false }
    return AEDeterminePermissionToAutomateTarget(target, typeWildCard, typeWildCard, false) == noErr
}

final class AppModel: ObservableObject {
    private let defaults: UserDefaults
    // registers or releases the shortcut after it changes or while it is being recorded
    var shortcutChanged: () -> Void = {}
    // closes the popover before another app is opened
    var open: (URL) -> Void = { NSWorkspace.shared.open($0) }

    @Published var tab = Tab.general
    @Published var trusted = true
    @Published private(set) var recording = false
    // the recorder is taking the undo shortcut rather than the save shortcut
    @Published private(set) var recordingUndo = false
    @Published private(set) var combo: (code: Int, modifiers: Int, label: String)?
    @Published private(set) var message: String?
    // text in the template editor, kept while the popover is closed until it is saved
    @Published var draft = ""
    private var loaded = ""

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload()
    }

    // values can also change from Terminal, so they are read again each time the popover opens
    func reload() {
        objectWillChange.send()
        undoMessage = nil
        // access may have been allowed since the last failure; asks without showing a prompt
        if notesDenied && notesAllowed() { notesError = 0 }
        if draft == loaded { draft = template; loaded = draft }
    }

    var shortcut: Shortcut { Shortcut(rawValue: defaults.string(forKey: "shortcut") ?? "") ?? .doubleShift }
    var hotKeyLabel: String? { defaults.string(forKey: "hotKeyLabel") }
    var hotKey: (code: Int, modifiers: Int) {
        (defaults.integer(forKey: "hotKeyCode"), defaults.integer(forKey: "hotKeyModifiers"))
    }

    // Control-Option-Z until another is recorded; nil after it is removed
    var undoKey: (code: Int, modifiers: Int, label: String)? {
        guard let label = defaults.string(forKey: "undoKeyLabel") else { return (kVK_ANSI_Z, controlKey | optionKey, "⌃⌥Z") }
        if label.isEmpty { return nil }
        return (defaults.integer(forKey: "undoKeyCode"), defaults.integer(forKey: "undoKeyModifiers"), label)
    }

    func removeUndoKey() {
        objectWillChange.send()
        defaults.set("", forKey: "undoKeyLabel")
        shortcutChanged()
    }

    var append: Bool {
        get { defaults.object(forKey: "append") as? Bool ?? true }
        set { objectWillChange.send(); defaults.set(newValue, forKey: "append") }
    }

    var keepInClipboard: Bool {
        get { defaults.bool(forKey: "keepInClipboard") }
        set { objectWillChange.send(); defaults.set(newValue, forKey: "keepInClipboard") }
    }

    var groupBySource: Bool {
        get { defaults.object(forKey: "groupBySource") as? Bool ?? true }
        set { objectWillChange.send(); defaults.set(newValue, forKey: "groupBySource") }
    }

    @Published private(set) var undoMessage: String?
    // macOS refused to let the app control Notes
    var notesDenied: Bool { notesError == -1743 }
    var canUndo: Bool { lastSave?.undone == false }
    var canRedo: Bool { lastSave?.undone == true }

    func undo() { undoMessage = undoLastSave() }
    func redo() { undoMessage = redoLastSave() }

    var skipDuplicates: Bool {
        get { defaults.object(forKey: "skipDuplicates") as? Bool ?? true }
        set { objectWillChange.send(); defaults.set(newValue, forKey: "skipDuplicates") }
    }

    var hasHistory: Bool { !(defaults.stringArray(forKey: "savedHashes") ?? []).isEmpty }

    func forgetHistory() {
        objectWillChange.send()
        defaults.removeObject(forKey: "savedHashes")
    }

    var template: String { currentTemplate(defaults) }

    func saveTemplate() {
        objectWillChange.send()
        defaults.set(draft, forKey: "template")
        loaded = draft
    }

    func resetTemplate() {
        defaults.removeObject(forKey: "template")
        draft = template
        loaded = draft
    }

    func choose(_ option: Shortcut) {
        if option == .custom { startRecording(); return }
        if option == .controlI, let key = undoKey, (key.code, key.modifiers) == (kVK_ANSI_I, controlKey) { removeUndoKey() }
        recording = false
        store(option)
    }

    func startRecording(undo: Bool = false) {
        recordingUndo = undo
        combo = nil
        message = nil
        recording = true
        // releases the current shortcut so that it can be typed into the recorder
        shortcutChanged()
    }

    func stopRecording() {
        message = nil
        guard recording else { return }
        recording = false
        shortcutChanged()
    }

    // nil means that the keys cannot be used
    func record(_ new: (code: Int, modifiers: Int, label: String)?) {
        combo = new
        message = new == nil ? "⌘C is not available" : nil
    }

    func saveRecording() {
        guard recording, let combo = combo else { return }
        // both shortcuts are released while recording, so a clash between them has to be checked here
        let other: (code: Int, modifiers: Int)? = recordingUndo
            ? (shortcut == .custom ? hotKey : shortcut == .controlI ? (kVK_ANSI_I, controlKey) : nil)
            : undoKey.map { ($0.code, $0.modifiers) }
        if let other = other, other == (combo.code, combo.modifiers) { message = "That shortcut is already used"; return }
        // try it first, so that a combination that cannot be registered does not replace the working one
        var test: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(combo.code), UInt32(combo.modifiers), EventHotKeyID(signature: 0x53544E31, id: 2), GetApplicationEventTarget(), 0, &test)
        if let test = test { UnregisterEventHotKey(test) }
        guard status == noErr else { log("register status \(status)"); message = "That shortcut is not available"; return }
        if recordingUndo {
            objectWillChange.send()
            defaults.set(combo.code, forKey: "undoKeyCode")
            defaults.set(combo.modifiers, forKey: "undoKeyModifiers")
            defaults.set(combo.label, forKey: "undoKeyLabel")
            recording = false
            message = nil
            shortcutChanged()
            return
        }
        defaults.set(combo.code, forKey: "hotKeyCode")
        defaults.set(combo.modifiers, forKey: "hotKeyModifiers")
        defaults.set(combo.label, forKey: "hotKeyLabel")
        recording = false
        message = nil
        store(.custom)
    }

    private func store(_ option: Shortcut) {
        objectWillChange.send()
        defaults.set(option.rawValue, forKey: "shortcut")
        log("shortcut \(option.rawValue)")
        shortcutChanged()
    }
}
