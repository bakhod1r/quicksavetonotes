cask "savetonotes" do
  version "1.0.0"
  sha256 "a841295c7ec6595cf7dea89905f337a6f32b6bb17a2664b40742b4afcc6595a5"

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
