// the tabbed popover of the menu bar icon
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TabView(selection: $model.tab) {
            scrolling(general).onDisappear { model.stopRecording() }.tabItem { Text("General") }.tag(Tab.general)
            page(templateEditor).tabItem { Text("Template") }.tag(Tab.template)
            page(about).tabItem { Text("About") }.tag(Tab.about)
        }
        .padding(12)
        .frame(width: 420, height: 580)
    }

    private func page<Content: View>(_ content: Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // the warnings can make the page taller than the popover
    private func scrolling<Content: View>(_ content: Content) -> some View {
        GeometryReader { size in
            ScrollView { page(content).frame(minHeight: size.size.height, alignment: .topLeading) }
        }
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var general: some View {
        if !model.trusted {
            Label("Accessibility access is missing, so nothing can be saved.", systemImage: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Accessibility Settings…") {
                model.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            Divider()
        }
        if model.notesDenied {
            Label("Access to Notes is not allowed, so nothing can be saved.", systemImage: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Automation Settings…") {
                model.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
            }
            Divider()
        }
        row("Shortcut") {
            Picker("Shortcut", selection: Binding(get: { model.recording && !model.recordingUndo ? .custom : model.shortcut },
                                                  set: { model.choose($0) })) {
                ForEach(Shortcut.allCases, id: \.self) { option in
                    Text(option == .custom ? model.hotKeyLabel.map { "Custom: \($0)" } ?? "Custom…" : option.title).tag(option)
                }
            }
            .labelsHidden()
        }
        if model.recording && !model.recordingUndo {
            recorder
        } else if model.shortcut == .custom {
            Button("Change Keys…") { model.startRecording() }
        }
        row("Save to") {
            Picker("Save to", selection: $model.append) {
                Text("One note").tag(true)
                Text("New note each time").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        caption(model.append ? "Everything goes into the note titled SaveToNotes."
                             : "Each selection becomes its own note.")
        if model.append {
            option("Group by app and site", "A centered heading when the app or site changes, and the date above each entry.", $model.groupBySource)
        }
        Divider()
        option("Skip duplicates", "Saved text is not added again. With {url}, each page counts separately.", $model.skipDuplicates)
        if model.skipDuplicates {
            Button("Forget Saved History") { model.forgetHistory() }.disabled(!model.hasHistory).padding(.leading, 20)
        }
        option("Keep copy in clipboard", "The selected text can be pasted afterwards.", $model.keepInClipboard)
        Divider()
        HStack {
            Button("Undo Last Save") { model.undo() }.disabled(!model.canUndo)
            Button("Redo") { model.redo() }.disabled(!model.canRedo)
        }
        if let message = model.undoMessage { caption(message) }
        if model.recording && model.recordingUndo {
            recorder
        } else {
            HStack {
                caption(model.undoKey.map { "Undo shortcut: \($0.label)" } ?? "No undo shortcut")
                Spacer()
                Button("Change…") { model.startRecording(undo: true) }
                if model.undoKey != nil { Button("Remove") { model.removeUndoKey() } }
            }
        }
        Spacer()
        HStack {
            Spacer()
            Button("Quit SaveToNotes") { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
    }

    @ViewBuilder private var recorder: some View {
        ShortcutRecorder { model.record($0) }.frame(height: 24)
        HStack {
            caption(model.message ?? "Press keys with ⌃, ⌥ or ⌘, or a function key.")
            Spacer()
            Button("Cancel") { model.stopRecording() }.keyboardShortcut(.cancelAction)
            Button("Save") { model.saveRecording() }.keyboardShortcut(.defaultAction).disabled(model.combo == nil)
        }
    }

    private func row<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack {
            Text(title).frame(width: 70, alignment: .leading)
            content()
        }
    }

    private func option(_ title: String, _ help: String, _ isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: isOn)
            caption(help).padding(.leading, 20)
        }
    }

    @ViewBuilder private var templateEditor: some View {
        if model.append && model.groupBySource {
            HStack {
                caption("Not used while “Group by app and site” is on.")
                Spacer()
                Button("Use Template Instead") { model.groupBySource = false }
            }
        }
        Picker("Preset", selection: Binding(
            get: { templates.first { $0.format == model.draft }?.format ?? "" },
            set: { if !$0.isEmpty { model.draft = $0; model.saveTemplate() } })) {
            ForEach(templates, id: \.format) { Text($0.title).tag($0.format) }
            Text("Custom").tag("")
        }
        TemplateEditor(text: $model.draft).frame(height: 68)
        caption("Placeholders: {text} {date} {time} {weekday} {iso} {app} {title} {file} {site} {url}")
        Text("Preview").font(.headline)
        ScrollView {
            Text(render(model.draft.isEmpty ? "{text}" : model.draft, sample))
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .cornerRadius(4)
        HStack {
            if model.draft != model.template { caption("Not saved") }
            Spacer()
            Button("Reset to Default") { model.resetTemplate() }
            Button("Save") { model.saveTemplate() }.keyboardShortcut("s").disabled(model.draft == model.template)
        }
    }

    private var sample: [String: String] {
        ["text": "The selected text.", "date": "Nov 27, 2026", "time": "14:30", "app": "Safari",
         "site": "example.com", "url": "https://www.example.com/article",
         "title": "An Example Article", "file": "report.pdf", "weekday": "Friday", "iso": "2026-11-27 14:30"]
    }

    @ViewBuilder private var about: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
            Text("SaveToNotes").font(.title2.bold())
            caption(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                .map { "Version \($0)" } ?? "Source build")
            Button("GitHub") { model.open(URL(string: "https://github.com/bakhod1r/quicksavetonotes")!) }
            Button("Open Log File") { model.open(logFile) }
            caption("MIT License · © 2026 bakhod1r")
        }
        .frame(maxWidth: .infinity)
    }
}
