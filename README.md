<div align="center">

<img src="docs/icon.svg" width="96" alt="SaveToNotes icon">

# SaveToNotes

**Select text, press <kbd>Shift</kbd> <kbd>Shift</kbd>, and it is in Apple Notes.**

[![Release](https://img.shields.io/github/v/release/bakhod1r/quicksavetonotes)](https://github.com/bakhod1r/quicksavetonotes/releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-native-orange?logo=swift&logoColor=white)

[Website](https://bakhod1r.github.io/quicksavetonotes/) · [Download](https://github.com/bakhod1r/quicksavetonotes/releases/latest) · [Report a problem](https://github.com/bakhod1r/quicksavetonotes/issues)

</div>

No dialog, and Notes stays in the background.

```sh
brew tap bakhod1r/tap
brew trust --cask bakhod1r/tap/savetonotes
brew install --cask savetonotes
```

<div align="center">
<a href="https://bakhod1r.github.io/quicksavetonotes/intro.mp4"><img src="docs/intro.jpg" width="720" alt="Watch the 21-second intro video"></a>
<br><a href="https://bakhod1r.github.io/quicksavetonotes/intro.mp4">▶ Watch the 21-second intro</a>
</div>

## Features

**Capture**
- Save the selection from any app with a double tap of Shift, Command, Option or Control, with Control-I, or with your own shortcut.
- **Save Selection** in the right-click menu of the icon.
- The clipboard is restored after a capture, or keeps a copy if you choose.

**Organize**
- One running **SaveToNotes** note, or a new note each time.
- Headings by app, site and file (for example a PDF), with the date above each entry.
- Template presets and placeholders: `{text}` `{date}` `{time}` `{weekday}` `{iso}` `{app}` `{title}` `{file}` `{site}` `{url}`.
- A template editor with a live preview.

**Control**
- Undo and Redo, plus a global undo shortcut (**Control-Option-Z**, changeable).
- Duplicates are skipped; only fingerprints of saved text are stored.
- The result appears under the menu bar icon, for example **Saved to Notes (2)**.
- Clear warnings when Accessibility or Notes access is missing.

**Light and private**
- Native Swift, no third-party dependencies.
- No network requests.

## Install with Homebrew

```sh
brew tap bakhod1r/tap
brew trust --cask bakhod1r/tap/savetonotes
brew install --cask savetonotes
```

Then grant the [permissions](#permissions). Upgrade with `brew upgrade --cask savetonotes`, remove with `brew uninstall --cask savetonotes` (`--zap` also removes settings and logs).

## Install from the package

Download `SaveToNotes-<version>.pkg` from the [latest release](https://github.com/bakhod1r/quicksavetonotes/releases/latest) and open it. The package is not notarized, so macOS blocks it the first time: open System Settings > Privacy & Security and choose **Open Anyway**.

Requires macOS 13 or newer. Then grant the [permissions](#permissions).

Remove a copy installed from source first (see Uninstall), because both use the same agent name. Package installs live in `/Applications` and `/Library/LaunchAgents`.

To build the package yourself: `./build-pkg.sh 1.2.0`

## Install from source

Requires the Xcode Command Line Tools (`xcode-select --install`). Developed on macOS 27.

```sh
git clone https://github.com/bakhod1r/quicksavetonotes.git
cd quicksavetonotes
./install.sh
```

Then grant the [permissions](#permissions).

### Stable signing (optional)

Each source build is signed ad hoc, so Accessibility access has to be granted again after every install. To avoid that, create a local self-signed certificate once:

```sh
./scripts/setup-signing.sh
```

It lists its changes and asks before making them: it adds the **SaveToNotes Local** certificate and key to your login keychain. `install.sh` then signs with it and no longer resets the grant. If signing fails because the certificate is not trusted, run the script with `--trust`. The first time, run `tccutil reset Accessibility local.savetonotes` before `./install.sh` to clear the old grant. macOS may ask to let `codesign` use the key. To remove the certificate:

```sh
security delete-identity -t -c "SaveToNotes Local" ~/Library/Keychains/login.keychain-db
```

## Permissions

1. Enable **SaveToNotes** in System Settings > Privacy & Security > **Accessibility**.
2. On first use, allow it to control **Notes**.

**After an upgrade** the Accessibility switch may look on while the app still has no access, because the package is signed ad hoc. Remove the old **SaveToNotes** entry with **−** and add the app again, or run:

```sh
tccutil reset Accessibility local.savetonotes
launchctl kickstart -k gui/$(id -u)/local.savetonotes
```

## Usage

Select text, then tap Shift twice quickly (the default).

Click the SaveToNotes icon in the menu bar to open the settings popover, with the tabs **General**, **Template** and **About**. Right-click (or Control-click) the icon for **Save Selection**, **Settings…** and **Quit SaveToNotes**. The shortcut does nothing while the popover is open. While Accessibility access is missing, the icon shows a warning triangle and **General** has a button that opens the setting.

To change the shortcut, open **Shortcut** on **General** and choose **Double Shift**, **Double Command**, **Double Option**, **Double Control**, **Control-I** or **Custom…**, which records any combination with Control, Option or Command, or a function key; press **Save** to keep it. The choice is saved. **Quit SaveToNotes** (Command-Q on **General**) stops the app until you open it again or log in.

Selections are appended to one note titled **SaveToNotes**; deleting or moving the note to another folder creates a new one. Choose **New note each time** next to **Save to** to get a separate note each time.

**Group by app and site** (on by default, **One note** mode) writes a centered `----- App / site / file -----` heading when the app, site or file (for example a PDF) changes, then the date and time above each selection. The template is not used while it is on.

**Undo Last Save** and **Redo** on **General** remove the last entry and put it back. They work until the app quits, and leave the note alone if it was edited after the save. Undoing a save that created a note moves that note to Recently Deleted. **Control-Option-Z** undoes the last save from any app; **Change…** under the buttons records another combination and **Remove** turns it off.

**Skip duplicates** (on by default) leaves out text that was already saved. When the entry includes `{url}`, only the same text from the same page is a duplicate, so one error message saved from two pages keeps both addresses (with **Group by app and site** on, entries do not include `{url}`). The app stores only fingerprints of the last 500 selections, not the text; **Forget Saved History** clears them. In **One note** mode they are also cleared when that note has been deleted or moved.

To add details to each entry, choose a preset on the **Template** tab: for example **Quote** or **Journal** (**Text Only** is the default). For your own format, edit the text and press **Save**; a preview with sample values is shown below it. Use `{text}`, `{date}`, `{time}`, `{app}`, `{site}` (host of the page address, without `www.`), `{url}` and `{file}`. **Reset to Default** returns to **Text Only**. The template can also be set from Terminal:

Presets: **Text Only**, **Text + Source**, **Text + Link**, **Text + File**, **Header + Text + Link**, **Quote**, **Article**, **Research Note**, **Journal**, **Timeline**, **One-line Log**, **Bullet**, **To-do**, **Idea**, **Read Later**, **Snippet**. `{title}` is the window title, `{file}` the name of the open file, `{weekday}` the day name and `{iso}` the date as `yyyy-MM-dd HH:mm`.

```sh
defaults write local.savetonotes template -string $'{text}\n{app} · {url}'
```

Empty values are removed together with their separator or line, and the text is added at the end if the template has no `{text}`. With **New note each time**, the first line becomes the note title. `{url}` and `{site}` are filled only when the app exposes the page address through Accessibility, so they may be empty in some browsers.

For double taps, each tap must be shorter than 0.3 s, with less than 0.4 s between taps and no other key or click in between.

A short message under the menu bar icon shows the result, for example **Saved to Notes (2)**; the number counts saves since the app started.

## How it works

A small background agent watches for the shortcut and reads the selection through the Accessibility API. If the app does not offer it that way, the agent sends Command-C and then restores the previous clipboard. The text is saved through AppleScript. Turn on **Keep copy in clipboard** under **General** to leave the selected text in the clipboard as well (off by default). When grouping is on, or the template needs them, it also reads the page address, window title and document name of the focused window through the Accessibility API. What ends up in the entry is saved in the note and not logged. It makes no network requests.

## Limitations

- Appending rewrites the note body, so images, attachments or checklists you add to the **SaveToNotes** note yourself may be lost.
- Apps that already use the chosen shortcut (for example JetBrains IDEs with double Shift) will react to it too.
- Some editors copy the whole line when nothing is selected, so the shortcut there saves that line.
- Only plain text is saved. Apps that block copying are not supported.
- In apps where the selection has to be copied with Command-C, the clipboard is briefly overwritten, so clipboard managers may record it.

## Troubleshooting

If saving fails with a message about **Automation**, allow SaveToNotes to control **Notes** in System Settings > Privacy & Security > Automation.

Log: `~/Library/Logs/SaveToNotes.log`, capped at 512 KB; the previous one is kept as `SaveToNotes.log.1`.

## Uninstall

Homebrew install:

```sh
brew uninstall --cask savetonotes
```

Source install:

```sh
launchctl bootout gui/$(id -u)/local.savetonotes
```

Then move `~/Applications/SaveToNotes.app` and `~/Library/LaunchAgents/local.savetonotes.plist` to the Trash.

Package install without Homebrew:

```sh
launchctl bootout gui/$(id -u)/local.savetonotes
sudo mv /Applications/SaveToNotes.app /Library/LaunchAgents/local.savetonotes.plist ~/.Trash/
sudo pkgutil --forget local.savetonotes
```

## License

MIT, see [LICENSE](LICENSE).
