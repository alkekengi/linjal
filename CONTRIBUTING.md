# Contributing to Linjal

Bug reports, translations and code are all welcome. For a new feature, open an [issue](https://github.com/alkekengi/linjal/issues) first, so that we can agree on it before you spend time on it.

## Build and run

You need macOS 13 or later and a Swift 6 compiler (Xcode or its Command Line Tools). The Control Center buttons are added only if Xcode is installed.

```bash
./scripts/build-app.sh
open dist/Linjal.app
```

`project.yml` also generates an Xcode project with [XcodeGen](https://github.com/yonaskolb/XcodeGen).

| Folder | What is in it |
|---|---|
| `LinjalApp` | The app: rulers, guides, menu and settings |
| `LinjalCore` | Units, ticks and saved settings, with their tests |
| `Controls` | The Control Center buttons |
| `Translations` | The texts of the app |
| `site` | The website |
| `web` | The sources of the README animation and of the picture for links |
| `Installer` | The look of the installer window |
| `scripts` | Everything that builds, packs and checks Linjal, explained in [`scripts/README.md`](scripts/README.md) |

## Test

The unit tests need Xcode:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path LinjalCore
```

`scripts/smoke.sh` tests the running app. It needs the generated Xcode project already built, takes over the mouse and keyboard while it runs, and quits Linjal.

## Translations

- **App:** `Translations/<language>.lproj/Localizable.strings`. The English text on the left is the key: change only the right side.
- **Website:** `site/text/<language>.json`. The English text is in `site/index.html`, and `data-text` gives each piece its name. Keep `<a>` and `</a>` where they are.

For a new language on the website, also add its code to `OTHERS` in `site/language.js` and its link at the bottom of `site/index.html`.

Use the words Apple uses in macOS for menus and settings. The app follows the language of the Mac.

## Website

It is one page without a build step: `index.html` holds the texts, `style.css` the look, `measure.js` the rulers and lines, `language.js` the languages. To see it at http://localhost:4173:

```bash
python3 -m http.server 4173 --directory site
```

Try it at 340 pixels wide and in Hebrew, which reads from right to left. `wrangler.jsonc` holds the Cloudflare settings that publish it.

## Icon and pictures

Edit the app icon, `LinjalApp/Linjal.icon`, with Icon Composer. [`scripts/README.md`](scripts/README.md) has the commands that make the icon, the animation and the pictures again. [BRANDING.md](BRANDING.md) has the name, colors, type and tone.

## Pull requests

- One change at a time, with a sentence on what it solves.
- Run `./scripts/check.sh` and the unit tests: CI runs the same ones. It has no Mac, so also build the app if you changed Swift code.
- For something you can see, add a picture before and after.
- A new text in the app goes in every file in `Translations`. If you do not speak a language, say so in the pull request.

## Release

1. Set the version in `LinjalApp/Info.plist` and run `./scripts/make-release.sh`.
2. Publish the release on GitHub with `Linjal.dmg`, `Linjal.zip` and the zip with the version in its name, all from `dist`.
3. Copy `Casks/linjal.rb`, which now has the right version and checksum, to `Casks` in the Homebrew tap.
