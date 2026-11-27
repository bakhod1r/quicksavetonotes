# SaveToNotes

Select text in a macOS app, press **Shift twice**, and it becomes a new note in Apple Notes. No dialog, and Notes stays in the background.

## Install from the package

Download `SaveToNotes-1.0.0.pkg` from [Releases](https://github.com/bakhod1r/savetonotes/releases) and open it. The package is not notarized, so macOS blocks it the first time: open System Settings > Privacy & Security and choose **Open Anyway**.

After installing, enable **SaveToNotes** in Privacy & Security > Accessibility, then log out and back in. On first use, allow it to control **Notes**. Requires macOS 13 or newer.

Remove a copy installed from source first (see Uninstall), because both use the same agent name. Package installs live in `/Applications` and `/Library/LaunchAgents`.

To build the package yourself: `./build-pkg.sh 1.0.0`

## Install from source

Requires the Xcode Command Line Tools (`xcode-select --install`). Developed on macOS 27.

```sh
git clone https://github.com/bakhod1r/savetonotes.git
cd savetonotes
./install.sh
```

Then:

1. Enable **SaveToNotes** in System Settings > Privacy & Security > Accessibility.
2. Restart the agent: `launchctl kickstart -k gui/$(id -u)/local.savetonotes`
3. On first use, allow SaveToNotes to control **Notes**.

## Usage

Select text, then tap Shift twice quickly. Each tap must be shorter than 0.3 s, with less than 0.4 s between taps and no other key or click in between.

## How it works

A small background agent watches for the double Shift, sends Command-C to the frontmost app, creates the note through AppleScript and restores the previous clipboard. It makes no network requests.

## Limitations

- Apps that already use double Shift (for example JetBrains IDEs) will react to it too.
- Some editors copy the whole line when nothing is selected, so a double Shift there saves that line.
- Only plain text is saved. Apps that block copying are not supported.
- The clipboard is briefly overwritten, so clipboard managers may record the selection.

## Troubleshooting

Log: `~/Library/Logs/SaveToNotes.log`

## Uninstall

```sh
launchctl bootout gui/$(id -u)/local.savetonotes
```

Then move `~/Applications/SaveToNotes.app` and `~/Library/LaunchAgents/local.savetonotes.plist` to the Trash.
