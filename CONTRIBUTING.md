# Contributing

Thanks for helping. Please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Report vulnerabilities as described in [SECURITY.md](SECURITY.md), not in public issues.

## Requirements

- macOS 13 or newer
- Xcode Command Line Tools (`xcode-select --install`)

The app lives in `Sources/`: `Core.swift` holds the pure logic (templates, escaping, double tap), `main.swift` the AppKit code, `AppModel.swift` the settings state, `SettingsView.swift` the SwiftUI popover and `Bridges.swift` the AppKit views inside it. There are no third-party dependencies.

## Check that it compiles

This builds into a temporary directory and does not touch your installed copy:

```sh
out="$(mktemp -d)"
swiftc Sources/*.swift -o "$out/SaveToNotes"
```

## Run the tests

`Tests/main.swift` is a plain runner for `Core.swift`, without XCTest or SwiftPM. It exits with a non-zero status on failure.

```sh
out="$(mktemp -d)"
swiftc Sources/Core.swift Tests/main.swift -o "$out/tests" && "$out/tests"
```

## Build the package

```sh
./build-pkg.sh 1.1.0
```

This creates a universal (arm64 and x86_64), unsigned `build/SaveToNotes-<version>.pkg`. An existing `build` directory is moved to a temporary directory first.

## Release to Homebrew

Pushing a `v<version>` tag builds the release and attaches an updated `savetonotes.rb` to it. Copy that file to `Casks/savetonotes.rb` in [bakhod1r/homebrew-tap](https://github.com/bakhod1r/homebrew-tap), and to `packaging/homebrew/` here. Always take it from the release: a local build has a different checksum.

## Manual testing

`./install.sh` builds the app, installs it to `~/Applications` and starts its launch agent. It replaces an earlier source install. If you installed from the package, remove that copy first, because both use the same agent name.

By default the app is signed ad hoc, so its signature changes on every build and the old Accessibility grant no longer applies. `install.sh` resets the grant; enable **SaveToNotes** again in System Settings > Privacy & Security > Accessibility. On first use, allow it to control **Notes**. To keep the grant across builds, see [Stable signing](README.md#stable-signing-optional). The package is always signed ad hoc.

Check what your change can affect:

- Each choice in the **Shortcut** list: double Shift, Command, Option, Control, Control-I and a recorded one, including closing the popover while recording.
- Left click, right click and **Save Selection**, and that focus returns to the previous app when the popover closes.
- Saving the same text twice with **Skip duplicates** on and off.
- **Template**: presets, Save, Reset to Default, the editing keys, and no capture while the popover is open.
- **Save to** with both options, including after deleting the **SaveToNotes** note.
- Multi-line text and the characters `& < > " \`.
- A non-QWERTY keyboard layout, if you change how the copy key is sent.
- Triggering with nothing selected.
- The previous clipboard contents are restored.

The log is `~/Library/Logs/SaveToNotes.log`, capped at 512 KB; the previous one is kept as `SaveToNotes.log.1`.

## Pull requests

- Open an issue first for large changes.
- Keep each pull request small and about one thing.
- Make sure the tests pass and `./build-pkg.sh` succeeds.
- Describe how you tested it, including the macOS version.
- Update `README.md` for user-visible changes, and add a line under **Unreleased** in `CHANGELOG.md`.
- Contributions are licensed under the project's [MIT License](LICENSE).
