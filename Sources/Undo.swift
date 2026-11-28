// undo and redo of the last save; kept in memory only, so quitting forgets it
import Cocoa

struct LastSave {
    var noteID: String
    let folderID: String
    // the save created the note, so undoing it deletes the note
    let created: Bool
    // the note body around the save, as Notes returned it
    var before: String
    var after: String
    let fingerprint: String
    let source: String?
    let previousSource: String?
    var undone = false
}

var lastSave: LastSave?

// error number of the last Notes script, 0 after a success
var notesError = 0

// the app waits for Notes on the main thread, so the wait is bounded
private func execute(_ source: String) -> NSAppleEventDescriptor? {
    var err: NSDictionary?
    let script = NSAppleScript(source: "with timeout of 30 seconds\n\(source)\nend timeout")
    guard let result = script?.executeAndReturnError(&err), err == nil else {
        notesError = err?[NSAppleScript.errorNumber] as? Int ?? -1
        log("notes error: \(err ?? [:])")
        return nil
    }
    notesError = 0
    return result
}

// sets "found"; -1728 means there is no such object, other errors are passed on
func findNoteScript(_ id: String, folder: String) -> String {
    """
    set found to false
    try
        tell application "Notes" to set found to exists note id "\(appleScriptString(id))" of folder id "\(appleScriptString(folder))"
    on error message number code
        if code is not -1728 then error message number code
    end try
    """
}

// false only when Notes answers that the note is not there
func noteExists(_ id: String, folder: String) -> Bool {
    execute(findNoteScript(id, folder: folder) + "\nreturn found")?.booleanValue != false
}

// runs a Notes script and returns the strings of the list it returns, or nil on an error
func runNotes(_ source: String) -> [String]? {
    guard let result = execute(source) else { return nil }
    guard result.numberOfItems > 0 else { return [] }
    return (1...result.numberOfItems).map { result.atIndex($0)?.stringValue ?? "" }
}

// replaces the note body only while it is still what the app left there, so that later edits are never lost
private func replaceScript(_ save: LastSave, expected: String, with body: String) -> String {
    """
    tell application "Notes"
        if not (exists note id "\(appleScriptString(save.noteID))" of folder id "\(appleScriptString(save.folderID))") then return {"missing"}
        set n to note id "\(appleScriptString(save.noteID))"
        considering case
            if (body of n) is not "\(appleScriptString(expected))" then return {"changed"}
        end considering
        set body of n to "\(appleScriptString(body))"
        return {"ok", body of n}
    end tell
    """
}

private func deleteScript(_ save: LastSave) -> String {
    """
    tell application "Notes"
        if not (exists note id "\(appleScriptString(save.noteID))" of folder id "\(appleScriptString(save.folderID))") then return {"missing"}
        set n to note id "\(appleScriptString(save.noteID))"
        considering case
            if (body of n) is not "\(appleScriptString(save.after))" then return {"changed"}
        end considering
        delete n
        return {"ok"}
    end tell
    """
}

private func createScript(_ save: LastSave) -> String {
    """
    tell application "Notes"
        set n to make new note at folder id "\(appleScriptString(save.folderID))" with properties {body:"\(appleScriptString(save.after))"}
        return {"ok", id of n, body of n}
    end tell
    """
}

private func problem(_ status: String?) -> String {
    switch status {
    case "changed": return "The note was edited since, so it was left as it is."
    case "missing": return "The note was deleted or moved."
    default: return notesProblem(notesError, otherwise: "Notes could not do that.")
    }
}

// a note that is gone cannot be undone or redone any more
private func failed(_ status: String?) -> String {
    if status == "missing" { lastSave = nil }
    return problem(status)
}

// both return a short message for the settings
func undoLastSave() -> String {
    guard var save = lastSave, !save.undone else { return "Nothing to undo." }
    let result = runNotes(save.created ? deleteScript(save) : replaceScript(save, expected: save.after, with: save.before))
    guard let result = result, result.first == "ok" else { return failed(result?.first) }
    if !save.created, result.count > 1 { save.before = result[1] }
    save.undone = true
    lastSave = save
    let defaults = UserDefaults.standard
    defaults.set((defaults.stringArray(forKey: "savedHashes") ?? []).filter { $0 != save.fingerprint }, forKey: "savedHashes")
    defaults.set(save.previousSource, forKey: "lastSource")
    savedCount = max(0, savedCount - 1)
    log("undone")
    return "Last save removed."
}

func redoLastSave() -> String {
    guard var save = lastSave, save.undone else { return "Nothing to redo." }
    let result = runNotes(save.created ? createScript(save) : replaceScript(save, expected: save.before, with: save.after))
    guard let result = result, result.first == "ok" else { return failed(result?.first) }
    let defaults = UserDefaults.standard
    if save.created, result.count > 2 {
        save.noteID = result[1]
        save.after = result[2]
        if defaults.object(forKey: "append") as? Bool ?? true { defaults.set(save.noteID, forKey: "noteID") }
    } else if !save.created, result.count > 1 {
        save.after = result[1]
    }
    save.undone = false
    lastSave = save
    defaults.set(remembering(save.fingerprint, in: defaults.stringArray(forKey: "savedHashes") ?? []), forKey: "savedHashes")
    defaults.set(save.source, forKey: "lastSource")
    savedCount += 1
    log("redone")
    return "Saved again."
}
