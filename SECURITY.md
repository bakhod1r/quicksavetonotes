# Security Policy

## Supported versions

Only the latest release receives fixes.

## Reporting a vulnerability

Please do not open a public issue. Report privately through GitHub Security Advisories: [Report a vulnerability](https://github.com/bakhod1r/quicksavetonotes/security/advisories/new).

Include the affected version, your macOS version, steps to reproduce and the impact. Remove personal text from logs.

## Permissions the app uses

- **Accessibility**: to watch for the shortcut and send Command-C to the frontmost app. While a double-tap shortcut is selected, it monitors global modifier, key and mouse-button events to detect the taps.
- **Automation (Notes)**: to create and update notes through AppleScript.

The app also reads the clipboard to get the selection and then restores the previous contents. It makes no network requests. It runs as a per-user launch agent. Builds are signed ad hoc and the installer package is neither signed nor notarized.
