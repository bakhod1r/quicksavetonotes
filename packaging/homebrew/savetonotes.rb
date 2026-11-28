cask "savetonotes" do
  version "1.1.0"
  sha256 "42a71b8a4be283b7fc6f200a5f286a7d9a6c93434d93901c3d7d620410653ff5"

  url "https://github.com/bakhod1r/quicksavetonotes/releases/download/v#{version}/SaveToNotes-#{version}.pkg"
  name "SaveToNotes"
  desc "Save selected text to Apple Notes with a shortcut"
  homepage "https://github.com/bakhod1r/quicksavetonotes"

  depends_on macos: :ventura

  pkg "SaveToNotes-#{version}.pkg"

  uninstall launchctl: "local.savetonotes",
            quit:      "local.savetonotes",
            pkgutil:   "local.savetonotes"

  zap trash: [
    "~/Library/Logs/SaveToNotes.log",
    "~/Library/Logs/SaveToNotes.log.1",
    "~/Library/Preferences/local.savetonotes.plist",
  ]

  caveats <<~EOS
    The package is not notarized. Enable SaveToNotes in
    System Settings > Privacy & Security > Accessibility after installing
    and after each upgrade (remove the old entry first if it is already on).

    Remove a copy installed from source first, because both use the same
    launch agent name.
  EOS
end
