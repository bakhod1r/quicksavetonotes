// pure logic without side effects, covered by Tests/main.swift
import Cocoa
import CryptoKit

// presets offered in the settings; the first one is the default
let templates = [
    (title: "Text Only", format: "{text}"),
    (title: "Text + Source", format: "{text}\n— {app}, {date} {time}"),
    (title: "Text + Link", format: "{text}\n{site}\n{url}"),
    (title: "Header + Text + Link", format: "{date} {time} · {app}\n{text}\n{url}"),
    (title: "Text + File", format: "{text}\n— {file}, {date}"),
    (title: "Quote", format: "“{text}”\n— {title}, {site}\n{url}"),
    (title: "Article", format: "{title}\n{site} · {date}\n{text}\n{url}"),
    (title: "Research Note", format: "{text}\nSource: {title}\nLink: {url}\nAccessed: {iso}"),
    (title: "Journal", format: "{weekday}, {date} · {time}\n{text}"),
    (title: "Timeline", format: "{time} · {app}\n{text}"),
    (title: "One-line Log", format: "[{iso}] {text}"),
    (title: "Bullet", format: "• {text}"),
    (title: "To-do", format: "☐ {text}\n— {app}, {date}"),
    (title: "Idea", format: "💡 {text}\n{date} · {app}\n#idea"),
    (title: "Read Later", format: "🔖 {title}\n{url}\n{text}\n#readlater"),
    (title: "Snippet", format: "----- {app} · {iso} -----\n{text}\n----------"),
]

// fills the placeholders in one pass, so braces inside the values are left alone
func render(_ template: String, _ values: [String: String]) -> String {
    let token = try! NSRegularExpression(pattern: "\\{(text|date|time|app|site|url|title|file|weekday|iso)\\}")
    func matches(_ s: String) -> [NSTextCheckingResult] { token.matches(in: s, range: NSRange(location: 0, length: s.utf16.count)) }
    // drops the parts whose placeholders are all empty, together with their separators
    func tidy(_ s: String, _ separators: [String]) -> String? {
        let names = matches(s).map { (s as NSString).substring(with: $0.range(at: 1)) }
        if !names.isEmpty && names.allSatisfy({ $0 != "text" && (values[$0] ?? "").isEmpty }) { return nil }
        guard let separator = separators.first else { return s }
        let parts = s.components(separatedBy: separator).compactMap { tidy($0, Array(separators.dropFirst())) }
        return parts.isEmpty ? nil : parts.joined(separator: separator)
    }
    let full = template.contains("{text}") ? template : template + "\n{text}"
    let lines = full.components(separatedBy: "\n").compactMap { line -> String? in
        let dash = line.hasPrefix("— ") ? "— " : ""
        guard let kept = tidy(String(line.dropFirst(dash.count)), [" · ", ", "]) else { return nil }
        let source = (dash + kept) as NSString
        var out = "", end = 0
        for m in matches(source as String) {
            out += source.substring(with: NSRange(location: end, length: m.range.location - end))
            out += values[source.substring(with: m.range(at: 1))] ?? ""
            end = m.range.location + m.range.length
        }
        return out + source.substring(from: end)
    }
    return lines.joined(separator: "\n")
}

func htmlEscape(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
}

// note body with one block per line of plain text
func noteHTML(_ text: String) -> String {
    var html = ""
    for line in text.components(separatedBy: .newlines) {
        let e = htmlEscape(line)
        html += "<div>\(e.isEmpty ? "<br>" : e)</div>"
    }
    return html
}

// name of the open file: from the window's document, a PDF address, or a part of the window title
func fileName(document: String, url: String, title: String) -> String {
    if let doc = URL(string: document), doc.isFileURL, !doc.hasDirectoryPath { return doc.lastPathComponent }
    if let web = URL(string: url), web.pathExtension.lowercased() == "pdf" { return web.lastPathComponent }
    // a known extension is required, so that site names such as example.com do not count
    let file = "\\.(pdf|docx?|xlsx?|pptx?|pages|numbers|key|epub|txt|md|rtf|csv|json|xml|ya?ml|html|css|jsx?|tsx?|swift|py|rb|go|rs|java|kt|c|cpp|h|cs|php|sh|sql|png|jpe?g)$"
    let parts = title.replacingOccurrences(of: " [—–|-] ", with: "\n", options: .regularExpression).components(separatedBy: "\n")
    let marks = CharacterSet(charactersIn: "●•*").union(.whitespaces)
    return parts.map { $0.trimmingCharacters(in: marks) }
        .first { $0.range(of: file, options: [.regularExpression, .caseInsensitive]) != nil } ?? ""
}

// "App / site / file", the heading shared by consecutive entries from the same place
func sourceName(_ values: [String: String]) -> String {
    [values["app"], values["site"], values["file"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " / ")
}

func headingHTML(_ source: String) -> String {
    source.isEmpty ? "" : "<div align=\"center\" style=\"text-align: center\"><b>----- \(htmlEscape(source)) -----</b></div>"
}

// the content of an AppleScript string literal, without the surrounding quotes
func appleScriptString(_ s: String) -> String {
    s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
}

// what to tell the user when a Notes script fails with this AppleScript error number
func notesProblem(_ code: Int, otherwise: String) -> String {
    switch code {
    case -1743: return "Allow SaveToNotes to control Notes in System Settings > Privacy & Security > Automation."
    case -1712: return "Notes did not respond. Check the note before trying again."
    default: return otherwise
    }
}

// stands for a saved selection, so that its text does not have to be stored
// page is the address written with the entry: the same text from another page is not a duplicate
func fingerprint(_ text: String, page: String = "") -> String {
    var normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\r\n", with: "\n")
    if !page.isEmpty { normalized += "\0" + page }
    return SHA256.hash(data: Data(normalized.utf8)).map { String(format: "%02x", $0) }.joined()
}

// the newest entries, without repeats
func remembering(_ entry: String, in list: [String], limit: Int = 500) -> [String] {
    Array((list.filter { $0 != entry } + [entry]).suffix(limit))
}

// double tap: two short taps of one modifier with no other key or click in between
struct DoubleTap {
    var tapLimit: TimeInterval = 0.3
    var gapLimit: TimeInterval = 0.4
    private var downAt: TimeInterval?
    private var lastTap: TimeInterval = 0

    // spelled out, because older compilers make the memberwise one private along with the state
    init(tapLimit: TimeInterval = 0.3, gapLimit: TimeInterval = 0.4) {
        self.tapLimit = tapLimit
        self.gapLimit = gapLimit
    }

    mutating func reset() { downAt = nil; lastTap = 0 }

    // takes every watched event and returns true when it completes a double tap
    mutating func handle(flagsChanged: Bool, keyCode: @autoclosure () -> Int, modifiers: @autoclosure () -> NSEvent.ModifierFlags,
                         time: TimeInterval, flag: NSEvent.ModifierFlags, keys: [Int]) -> Bool {
        guard flagsChanged, keys.contains(keyCode()) else { reset(); return false }
        let mods = modifiers().intersection([.shift, .control, .option, .command])
        if mods == flag {
            downAt = time
        } else if mods.isEmpty, let d = downAt, time - d < tapLimit {
            downAt = nil
            if time - lastTap < gapLimit { lastTap = 0; return true }
            lastTap = time
        } else {
            reset()
        }
        return false
    }
}
