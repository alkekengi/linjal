cask "linjal" do
  version "1.0.1"
  sha256 "607ea22fbca15345644bfb670dccfe4a24bc9c43487395c8d076e55f0c95034c"

  url "https://github.com/alkekengi/linjal/releases/download/v#{version}/Linjal-#{version}.zip"
  name "Linjal"
  desc "Rulers and guides on top of any app, on every display"
  homepage "https://github.com/alkekengi/linjal"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :ventura

  app "Linjal.app"

  uninstall quit: "io.github.alkekengi.linjal"

  zap trash: "~/Library/Preferences/io.github.alkekengi.linjal.plist"

  caveats <<~EOS
    Linjal is not notarized by Apple, so macOS blocks it the first time.
    Open it once, then choose Open Anyway in:
      System Settings > Privacy & Security
  EOS
end
