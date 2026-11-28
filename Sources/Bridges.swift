// AppKit views used inside the SwiftUI popover
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
    let onRecord: ((code: Int, modifiers: Int, label: String)?) -> Void

    func makeNSView(context: Context) -> Recorder {
        let recorder = Recorder()
        recorder.isEditable = false
        recorder.isSelectable = false
        recorder.isBezeled = true
        recorder.alignment = .center
        recorder.placeholderString = "Press keys…"
        recorder.onRecord = onRecord
        // it has no window yet
        DispatchQueue.main.async { recorder.window?.makeFirstResponder(recorder) }
        return recorder
    }

    func updateNSView(_ recorder: Recorder, context: Context) { recorder.onRecord = onRecord }
}

// plain text editor that leaves quotes, dashes and replacements as typed
struct TemplateEditor: NSViewRepresentable {
    @Binding var text: String

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(_ text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { text.wrappedValue = view.string }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.borderType = .bezelBorder
        let view = scroll.documentView as! NSTextView
        view.string = text
        view.delegate = context.coordinator
        view.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        view.isRichText = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        if let view = scroll.documentView as? NSTextView, view.string != text { view.string = text }
    }
}
