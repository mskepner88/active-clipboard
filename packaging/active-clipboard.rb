# Homebrew cask template for the skeptacularapps/tap tap.
# Publish this file as Casks/active-clipboard.rb in github.com/skeptacularapps/homebrew-tap.
# That repository is what `brew tap skeptacularapps/tap` installs from.
#
# Before publishing a version, set `version` and `sha256` from the signed DMG
# attached to this repo's GitHub Release. See docs/RELEASING.md.
# Bundle id: com.skeptacularapps.ActiveClipboard (Brand.bundleIdentifier).

cask "active-clipboard" do
  version "0.1.0"
  sha256 "REPLACE_WITH_THE_DMG_SHA256"

  url "https://github.com/mskepner88/active-clipboard/releases/download/v#{version}/ActiveClipboard-#{version}.dmg"
  name "Active Clipboard"
  desc "Menu bar clipboard manager for people who live in AI tools. Free, from Skeptacular Apps."
  homepage "https://github.com/mskepner88/active-clipboard"

  depends_on macos: ">= :sonoma"

  app "ActiveClipboard.app"

  uninstall quit: "com.skeptacularapps.ActiveClipboard"

  zap trash: [
    "~/Library/Application Support/ActiveClipboard",
  ]
end
