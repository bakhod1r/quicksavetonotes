// tests for Sources/Core.swift, see CONTRIBUTING.md
import Cocoa
import Carbon

var failures = 0, checks = 0

func check<T: Equatable>(_ actual: T, _ expected: T, _ name: String, line: Int = #line) {
    checks += 1
    if actual == expected { return }
    failures += 1
    print("FAIL line \(line): \(name): expected \(String(reflecting: expected)), got \(String(reflecting: actual))")
}

// template rendering
let source = "{text}\n— {app}, {date} {time}"
check(render("{text}\n{site}\n{url}", ["text": "a"]), "a", "lines with empty placeholders are dropped")
check(render("{text}\n{app} · {url}", ["text": "a", "app": "Safari"]), "a\nSafari", "empty part is dropped with its separator")
check(render("{text}", ["text": "{url} {date}", "url": "x"]), "{url} {date}", "braces in the text are untouched")
check(render("{app}: {text}", ["text": "a", "app": "{text}"]), "{text}: a", "braces in other values are untouched")
check(render(source, ["text": "a", "app": "Safari", "date": "d", "time": "t"]), "a\n— Safari, d t", "full source line")
check(render(source, ["text": "a", "date": "d", "time": "t"]), "a\n— d t", "dash prefix kept without the app")
check(render(source, ["text": "a", "app": "Safari"]), "a\n— Safari", "dash prefix kept with only the app")
check(render(source, ["text": "a"]), "a", "dash line dropped when all values are empty")
check(render("{app}", ["text": "a", "app": "Safari"]), "Safari\na", "text appended")
check(render("{url}", ["text": "a"]), "a", "text appended, empty line dropped")

// HTML
check(htmlEscape("a < b && c > &lt;"), "a &lt; b &amp;&amp; c &gt; &amp;lt;", "HTML escaping")
check(noteHTML("<a>\n\nb"), "<div>&lt;a&gt;</div><div><br></div><div>b</div>", "empty lines")
check(noteHTML(""), "<div><br></div>", "empty text")

// AppleScript
check(appleScriptString("say \"hi\""), "say \\\"hi\\\"", "quotes")
check(appleScriptString("a\\b"), "a\\\\b", "backslash")
check(appleScriptString("\\\""), "\\\\\\\"", "backslash before quote")
for s in ["plain", "\"", "\\", "end\\", "\" & (do shell script \"x\") & \"", "two\nlines"] {
    let result = NSAppleScript(source: "return \"\(appleScriptString(s))\"")?.executeAndReturnError(nil)
    check(result?.stringValue, s, "AppleScript reads the literal back")
}

// double tap
struct Event {
    var time: TimeInterval
    var modifiers: NSEvent.ModifierFlags = []
    var key = kVK_Shift
    var flagsChanged = true
}

// number of double taps that the events complete
func taps(_ events: [Event], _ initial: DoubleTap = DoubleTap()) -> Int {
    var state = initial
    return events.filter {
        state.handle(flagsChanged: $0.flagsChanged, keyCode: $0.key, modifiers: $0.modifiers, time: $0.time,
                     flag: .shift, keys: [kVK_Shift, kVK_RightShift])
    }.count
}

func tap(_ start: TimeInterval, _ length: TimeInterval = 0.1, key: Int = kVK_Shift) -> [Event] {
    [Event(time: start, modifiers: .shift, key: key), Event(time: start + length, key: key)]
}

check(taps(tap(100) + tap(100.2)), 1, "valid double tap")
check(taps(tap(100)), 0, "single tap")
check(taps(tap(100, 0.35) + tap(100.4)), 0, "slow first tap")
check(taps(tap(100) + tap(100.2, 0.35)), 0, "slow second tap")
check(taps(tap(100) + tap(100.5)), 0, "slow gap")
check(taps(tap(100) + tap(100.5) + tap(100.7)), 1, "a late tap starts a new pair")
check(taps(tap(100) + tap(100.2) + tap(100.4)), 1, "third tap does not fire again")
check(taps(tap(100) + [Event(time: 100.15, key: kVK_ANSI_A, flagsChanged: false)] + tap(100.2)), 0, "key between taps")
check(taps([Event(time: 100, modifiers: .shift), Event(time: 100.05, key: kVK_ANSI_A, flagsChanged: false),
            Event(time: 100.1)] + tap(100.2)), 0, "key during a tap")
check(taps(tap(100) + [Event(time: 100.15, modifiers: .command, key: kVK_Command), Event(time: 100.17, key: kVK_Command)]
           + tap(100.2)), 0, "other modifier between taps")
check(taps(tap(100) + [Event(time: 100.2, modifiers: [.shift, .command]), Event(time: 100.25)]), 0, "other modifier held")
check(taps([Event(time: 100, modifiers: [.shift, .capsLock]), Event(time: 100.1, modifiers: .capsLock)] + tap(100.2)), 1,
      "Caps Lock is ignored")
check(taps(tap(100, key: kVK_RightShift) + tap(100.2, key: kVK_RightShift)), 1, "right Shift twice")
check(taps(tap(100) + tap(100.2, key: kVK_RightShift)), 1, "left then right Shift")
check(taps(tap(100, 0.35) + tap(100.9), DoubleTap(tapLimit: 0.5, gapLimit: 1)), 1, "custom thresholds")

check(fingerprint("a\r\nb") == fingerprint("  a\nb\n"), true, "same text, same fingerprint")
check(fingerprint("a") == fingerprint("A"), false, "case matters")
check(fingerprint("a", page: "") == fingerprint("a"), true, "no page, text only")
check(fingerprint("a", page: "u") == fingerprint("a\n", page: "u"), true, "same text, same page")
check(fingerprint("a", page: "u") == fingerprint("a", page: "v"), false, "same text, another page")
check(remembering("a", in: ["a", "b"]), ["b", "a"], "a repeat moves to the end")
check(remembering("c", in: ["a", "b"], limit: 2), ["b", "c"], "the oldest entry is dropped")

check(notesProblem(-1743, otherwise: "x").contains("Automation"), true, "denied access names the setting")
check(notesProblem(-1712, otherwise: "x").contains("did not respond"), true, "timeout")
check(notesProblem(-1728, otherwise: "x"), "x", "other errors use the fallback")

check(sourceName(["app": "Safari", "site": "example.com"]), "Safari / example.com", "app and site")
check(sourceName(["app": "Notes", "site": ""]), "Notes", "app without a site")
check(sourceName(["app": "Preview", "file": "report.pdf"]), "Preview / report.pdf", "app and file")
check(fileName(document: "file:///tmp/My%20Report.pdf", url: "", title: ""), "My Report.pdf", "document of the window")
check(fileName(document: "file:///tmp/project/", url: "", title: ""), "", "a folder is not a file")
check(fileName(document: "", url: "https://example.com/a/paper.pdf?x=1", title: ""), "paper.pdf", "PDF in a browser")
check(fileName(document: "", url: "", title: "● main.swift — quicksavetonotes"), "main.swift", "editor title")
check(fileName(document: "", url: "", title: "my-notes.pdf - Page 3"), "my-notes.pdf", "hyphen inside the name")
check(fileName(document: "", url: "", title: "Shop - example.com"), "", "a site is not a file")
check(render("{text}\n— {file}, {date}", ["text": "a", "file": "r.pdf", "date": "d"]), "a\n— r.pdf, d", "file preset")
check(headingHTML(""), "", "no heading without a source")
check(headingHTML("A<B").contains("----- A&lt;B -----"), true, "heading is escaped")

// every preset keeps the text and leaves no placeholder behind, with and without values
let filled = ["date": "D", "time": "T", "app": "A", "site": "S", "url": "U", "title": "W", "file": "N", "weekday": "F", "iso": "I"]
for preset in templates {
    for values in [filled, [:]] {
        let out = render(preset.format, values.merging(["text": "BODY"]) { $1 })
        check(out.contains("BODY") && !out.contains("{"), true, "preset \(preset.title)")
    }
}
check(Set(templates.map { $0.format }).count, templates.count, "presets are distinct")
for preset in templates { print("== \(preset.title) (nothing known)\n" + render(preset.format, ["text": "BODY"])) }

print("\(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
