cask "linjal" do
  version "1.1"
  sha256 "5ef1c49bd6e0f3b24c4b64a796d79fa52345c724268ea3fcad517aa5a9b90020"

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
