import Cocoa
import Carbon

func log(_ s: String) { print("\(Date()) \(s)"); fflush(stdout) }

func notify(_ s: String) {
    NSAppleScript(source: "display notification \"\(s)\" with title \"Save to Notes\"")?.executeAndReturnError(nil)
}

func save(_ text: String) {
    var html = ""
    for line in text.components(separatedBy: .newlines) {
        let e = line.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        html += "<div>\(e.isEmpty ? "<br>" : e)</div>"
    }
    let q = html.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    var err: NSDictionary?
    NSAppleScript(source: "tell application \"Notes\" to make new note with properties {body:\"\(q)\"}")?.executeAndReturnError(&err)
    if let err = err { log("notes error: \(err)"); notify("Allow access to Notes") }
    else { log("saved \(text.count) chars"); notify("Saved") }
}

func capture() {
    guard AXIsProcessTrusted() else {
        log("no accessibility permission")
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        return
    }
    // wait until user releases Shift, otherwise the app receives Shift+Cmd+C
    if CGEventSource.flagsState(.combinedSessionState).contains(.maskShift) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { capture() }
        return
    }
    let pb = NSPasteboard.general
    let backup: [NSPasteboardItem] = (pb.pasteboardItems ?? []).map { item in
        let copy = NSPasteboardItem()
        for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
        return copy
    }
    let before = pb.changeCount
    let src = CGEventSource(stateID: .hidSystemState)
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: down)
        e?.flags = .maskCommand
        e?.post(tap: .cghidEventTap)
    }
    func poll(_ n: Int) {
        if pb.changeCount != before {
            let text = pb.string(forType: .string) ?? ""
            pb.clearContents(); pb.writeObjects(backup)
            if !text.isEmpty { save(text) }
        } else if n > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { poll(n - 1) }
        } else { log("nothing selected") }
    }
    poll(20)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
// double Shift: two short Shift-only taps with no other key or click between them
var downAt: TimeInterval?
var lastTap: TimeInterval = 0
NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]) { e in
    let mods = e.modifierFlags.intersection([.shift, .control, .option, .command])
    guard e.type == .flagsChanged, e.keyCode == UInt16(kVK_Shift) || e.keyCode == UInt16(kVK_RightShift) else {
        downAt = nil; lastTap = 0; return
    }
    if mods == .shift {
        downAt = e.timestamp
    } else if mods.isEmpty, let d = downAt, e.timestamp - d < 0.3 {
        downAt = nil
        if e.timestamp - lastTap < 0.4 { lastTap = 0; log("double shift"); capture() }
        else { lastTap = e.timestamp }
    } else {
        downAt = nil; lastTap = 0
    }
}
log("started, trusted \(AXIsProcessTrusted())")
if !AXIsProcessTrusted() {
    _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
}
app.run()
