# Scripts

Every script builds or checks one thing. This page is written so that a person, or a coding agent, can run them without reading their code.

## Rules

- Run the commands from the root of the repository. They need macOS.
- Each script stops at the first error. **Exit code 0 means it worked.** Those that make a file print its path as they finish.
- Nothing here commits, pushes, publishes or installs anything.
- **Never run `smoke.sh` without asking the person at the Mac.** It takes over their mouse and keyboard and quits their Linjal. All the other scripts work in the background.
- `dist` is not in git. Everything else that a script writes is, so look at `git status` afterwards.

## Which one do I need?

| You changed, or want to | Run | It writes |
|---|---|---|
| Swift code, or the texts of the app | `./scripts/build-app.sh` | `dist/Linjal.app` |
| The app icon, `LinjalApp/Linjal.icon` | `./scripts/make-icon.sh`, then `build-app.sh` | `Icon/Linjal.icns`, `Icon/Assets.car` |
| The animation in the README, `web/demo` | `./scripts/make-demo.sh` | `.github/demo.gif` |
| The installer | `./scripts/make-dmg.sh` | `dist/Linjal.dmg` |
| Prepare a release | `./scripts/make-release.sh` | `dist/Linjal-<version>.zip`, `dist/Linjal.zip`, `dist/Linjal.dmg`, `Casks/linjal.rb` |
| Check texts, links and scripts (always safe) | `./scripts/check.sh` | Nothing |
| Test the logic (always safe) | `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path LinjalCore` | Nothing in git |
| Test the running app (**ask first**) | `./scripts/smoke.sh` | Nothing |

`DEVELOPER_DIR` points to Xcode because the Command Line Tools alone cannot run the tests.

The website needs no script: edit `site` and reload the page.

## build-app.sh

Builds the app with the Swift compiler, signs it for this Mac and replaces `dist/Linjal.app`.

- **Needs:** a Swift 6 compiler. The Control Center buttons also need Xcode; without it the app is built without them, and the script says so.
- **Argument:** where to put the app. The default is `dist/Linjal.app`. **Whatever is at that path is deleted first.**
- **Environment:** `BUNDLE_ID` for a test copy with its own settings, `SIGN_ID` for a signing identity, `XCODE` if Xcode is not in `/Applications`.
- **Check:** `codesign --verify --deep --strict dist/Linjal.app`
- **Good to know:** a running Linjal keeps running the old version until you quit it and open the new one.

A copy that does not touch your own guides and settings:

```bash
BUNDLE_ID=io.github.alkekengi.linjal.test ./scripts/build-app.sh dist/test/Linjal.app
```

## check.sh

Finds missing translations, broken links in the guides and the website, and mistakes in the scripts. It takes a few seconds and changes nothing.

- **Needs:** Python 3, Node.js and `shellcheck` (`brew install node shellcheck`). It also runs on Linux.
- **Check:** the last line is `All good.` Otherwise it lists the problems, each with its file.
- **CI** runs it with the unit tests on every pull request and every push to `main`: [`ci.yml`](../.github/workflows/ci.yml). It uses Linux only, so **it does not build the app**. Do that on a Mac with `build-app.sh` before you merge Swift code.
- `check.py` is a part of it. There is no need to run it alone.

## make-icon.sh

Turns the vector icon into the files that the app contains.

- **Needs:** Xcode 26 or later.
- **Environment:** `DEVELOPER_DIR` if Xcode is not in `/Applications`.
- **Commit:** both files in `Icon`, together with `LinjalApp/Linjal.icon`. Thanks to them, building the app does not need Xcode.

## make-demo.sh

Draws the page `web/demo/index.html` frame by frame and makes a GIF of it. It never records the screen.

- **Needs:** `ffmpeg` (`brew install ffmpeg`).
- **Argument:** where to put the GIF. The default is `.github/demo.gif`.
- **Edit:** `demo.js` says what happens and when, `style.css` how it looks. Open `index.html` in a browser to watch it.
- **Check:** look at the GIF. Keep it under 5 MB.
- **Keep:** Linjal shows where things are, it does not align them. When something moves into place, the pointer drags it.

## make-dmg.sh

Builds the app again and puts it in the installer: a window with Linjal, an arrow and the Applications folder.

- **Needs:** what `build-app.sh` needs, and `SetFile`, which comes with the Command Line Tools.
- **Argument:** where to put the installer. The default is `dist/Linjal.dmg`.
- **Look of the window:** `Installer/background.tiff` is the picture, `Installer/DS_Store` the places of the icons.
- **Check:** `hdiutil verify dist/Linjal.dmg`
- **If it fails** while attaching the disk, eject any disk named Linjal and run it again.

## make-release.sh

Makes the three files of a release and writes the version and checksum in `Casks/linjal.rb`.

- **Before:** set `CFBundleShortVersionString` in `LinjalApp/Info.plist`.
- **Needs:** Xcode. It refuses to make a release without the Control Center buttons.
- **Check:** this prints the checksum twice, and the two must be the same.

```bash
shasum -a 256 dist/Linjal-*.zip; grep sha256 Casks/linjal.rb
```

- **Every run changes the checksum**, even with the same code. Publish the files and the cask of the same run, or Homebrew will refuse the download.
- **After:** follow [Release](../CONTRIBUTING.md#release).

## smoke.sh

Clicks through the running app and checks what it saves.

- **It takes over the Mac:** it quits Linjal, then moves the mouse and types for about a minute. Nobody should touch anything meanwhile. It puts back the settings it found.
- **Needs:** a Retina main display, macOS in English, permission for the terminal in System Settings → Privacy & Security → Accessibility, and the Xcode version of the app:

```bash
xcodegen generate
xcodebuild -project Linjal.xcodeproj -scheme Linjal -configuration Debug build
```

- **Check:** the last line is `SMOKE failures=0`. Each line before it starts with `PASS` or `FAIL`.

## Pictures without a script

Run these only after changing the drawing. The fonts are in the repository.

The picture shown with links to Linjal, 1280x640:

```bash
swift web/social.swift site/font/zalando-sans-expanded.woff2 site/font/zalando-sans.woff2 site/social.png
```

The background of the installer, at 1x and 2x. `<folder>` is any empty folder:

```bash
swift Installer/background.swift site/font/zalando-sans.woff2 <folder>
tiffutil -cathidpicheck <folder>/background.png <folder>/background@2x.png -out Installer/background.tiff
```

If the icons must move in the installer too, `Installer/layout.py` explains how.
