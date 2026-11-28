# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.2.0] - 2026-11-28

### Changed

- "Skip duplicates": when the template has `{url}`, the same text from another page is saved too.

## [1.1.0] - 2026-11-28

### Added

- Homebrew cask, updated by the release workflow.
- The name of the open file (such as a PDF) in group headings, the `{file}` placeholder and the "Text + File" preset.
- Undo and Redo for the last save, on the General tab.
- Global undo shortcut (Control-Option-Z by default), changeable or removable.
- The popover closes on a click elsewhere, an app switch or a Space switch.
- Twelve more template presets and the `{title}`, `{weekday}` and `{iso}` placeholders.
- "Group by app and site" (on by default in One note mode): a heading when the source changes, and the date above each entry.
- "Skip duplicates" option (on by default); only fingerprints of saved text are stored.
- Tabbed settings popover (General, Template, About) with a live template preview; right-click the menu bar icon for Save Selection, Settings… and Quit.
- Warning icon in the menu bar while Accessibility access is missing.
- "Keep Copy in Clipboard" option; when off, the selection is read through Accessibility where possible, without touching the clipboard.
- Custom shortcut recorder.
- The menu bar icon blinks on the shortcut and shows the result.
- Log file written by the app itself, capped at 512 KB, keeping one previous file.
- Guard that ignores a new capture while one is in progress.
- Timeout while waiting for modifier keys to be released.
- MIT license.
- Menu bar icon with Quit.
- Selectable shortcut: double Shift, Command, Option or Control, or Control-I.
- Option to add to one note or create a new note each time.
- Guard against running a second copy.
- Note templates with presets and placeholders for the text, date, time, app and page address.
- Custom template editor.
- App icon and menu bar icon.
- Optional stable signing for source installs (`scripts/setup-signing.sh`), which keeps the Accessibility grant across builds.
- Tests for the core logic, run in CI.

### Changed

- The result is shown in a short message under the menu bar icon instead of a system notification.
- The copy key follows the keyboard layout.
- Capture waits until all modifier keys are released.
- The launch agent restarts the app only after an unsuccessful exit.

### Fixed

- A failed append (locked note, timeout) is reported instead of silently starting a second note.
- Waiting for Notes is limited to 30 seconds.
- Denied access to Notes is explained, with a button that opens the Automation setting.
- Detection of a deleted note no longer depends on the system language.
- Notification text is escaped before it is passed to AppleScript.

## [1.0.0] - 2026-11-27

### Added

- Save selected text to Apple Notes with double Shift.

[Unreleased]: https://github.com/bakhod1r/quicksavetonotes/compare/v1.2.0...HEAD
[1.2.0]: https://github.com/bakhod1r/quicksavetonotes/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/bakhod1r/quicksavetonotes/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/bakhod1r/quicksavetonotes/releases/tag/v1.0.0
