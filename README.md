<p align="center">
  <img src="site/icon.svg" alt="" width="112">
</p>

<h1 align="center">Linjal</h1>

<p align="center">Rulers and guides on top of any Mac app.</p>

<p align="center">
  <a href="https://github.com/alkekengi/linjal/actions/workflows/ci.yml"><img src="https://github.com/alkekengi/linjal/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="https://github.com/alkekengi/linjal/releases/latest"><img src="https://img.shields.io/github/v/release/alkekengi/linjal?label=release&color=2458FF" alt="Latest release"></a>
  <a href="https://github.com/alkekengi/linjal/releases"><img src="https://img.shields.io/github/downloads/alkekengi/linjal/total?label=downloads&color=FFD13B" alt="Total downloads"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-1D1D1F" alt="macOS 13 or later">
</p>

<p align="center">
  <a href="#install"><b>Install</b></a> ·
  <a href="https://linjal.alkekengi.workers.dev">Website</a> ·
  <a href="https://github.com/alkekengi/linjal/releases">Releases</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

<p align="center">
  <a href="https://linjal.alkekengi.workers.dev"><img src=".github/demo.gif" alt="The same app screen twice, Design and Build. They look alike, until guides come out of the rulers and run across both: in Build the title and the button are a few pixels off. The pointer drags them into place, up to the guides." width="820"></a>
</p>

**Is that button really lined up?** Pull a guide out of the edge of your screen and see. Linjal works over whatever is there: the browser, the simulator, a slide, a video call.

Free, open source, and it stays out of your screenshots.

> [!NOTE]
> 🇸🇪 🇳🇴 Linjal means *ruler* in Swedish and Norwegian. Say *lin-YAHL*, /lɪnˈjɑːl/.

## Install

With [Homebrew](https://brew.sh):

```bash
brew install --cask alkekengi/tap/linjal
```

Or [download the installer](https://github.com/alkekengi/linjal/releases/latest/download/Linjal.dmg) and drag Linjal onto Applications.

You need macOS 13 or later and a Mac with Apple silicon. There is no version for Intel processors.

> [!IMPORTANT]
> The first time, macOS blocks Linjal because it is not notarized by Apple. Open it once, then choose **Open Anyway** in **System Settings → Privacy & Security**.

## Your first minute

1. Drag from the ruler at the top of the screen: a horizontal guide follows the pointer. Drop it where you need it.
2. Do the same from the ruler on the side for a vertical one.
3. Keep working. Clicks go through to the app below.
4. Press <kbd>⌥</kbd><kbd>⇧</kbd><kbd>T</kbd> to hide everything, and again to bring it back.

> [!TIP]
> Cannot find Linjal? Open it again: it shows everything.

## Why you will keep it open

- **It works over everything.** Not a browser extension or a plugin: one set of guides for all your apps.
- **Every display has its own.** Each one remembers its guides, even after a restart or after being unplugged.
- **It stays out of your screenshots and recordings.** Unless you want it there.
- **A centimeter is a centimeter.** Linjal knows the size each display reports to macOS, so mm, cm and inches are real. There are px and pt too.
- **It measures.** <kbd>⇧</kbd>-drag along a ruler to measure a span.
- **It floats.** Need to measure just one window? Add a small ruler with its own zero and put it there.
- **It leaves you alone.** No account, no tracking, no permissions to grant. It goes online only when you choose *Check for Updates…*.

## Shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌥</kbd><kbd>⇧</kbd><kbd>H</kbd> | Horizontal guide under the pointer |
| <kbd>⌥</kbd><kbd>⇧</kbd><kbd>V</kbd> | Vertical guide under the pointer |
| <kbd>⌥</kbd><kbd>⇧</kbd><kbd>L</kbd> | Lock or unlock guides. Or right-click a ruler |
| <kbd>⌥</kbd><kbd>⇧</kbd><kbd>G</kbd> | Show or hide guides |
| <kbd>⌥</kbd><kbd>⇧</kbd><kbd>T</kbd> | Show or hide everything |
| <kbd>⌥</kbd><kbd>⇧</kbd><kbd>A</kbd> | Keep only the ruler under the pointer |

On macOS 26 or later there are buttons for **Control Center** too: choose *Edit Controls* and search for Linjal.

<details>
<summary><b>Everything you can do with guides and rulers</b></summary>

<br>

| To | Do this |
|---|---|
| Create a line parallel to a ruler | Drag from the ruler into the screen |
| Create a line across a ruler | Click the ruler at that number |
| Move a line | Drag it |
| Move it by one unit | Click it, keep the pointer on it and press an arrow key |
| Stop lines at round numbers | Turn on *Snap guides to the ruler* in *Settings…* |
| Change its color | Right-click it. *Settings…* has the color for new guides |
| Remove it | Drop a horizontal line on the top or bottom ruler, a vertical one on a side ruler. Or click it and press Delete |
| Change or remove a measurement | Right-click its number, or its stretch of ruler |
| Remove many lines at once | *Clear* in the menu, for one display, one floating ruler or everything. This cannot be undone |
| Move or resize a floating ruler | Drag its border or the arrows in its corner. Resize it from the bottom-right corner |

- Everything is in the menu of the L-shaped ruler icon in the menu bar. Sides, units, theme and opening at login are in *Settings…*.
- The *Normal* theme is readable over anything. *Invisible* leaves only ticks and numbers.
- With *Always Visible* off, rulers appear when the pointer gets near an edge.
- The arrow keys, Delete, Tab and Escape stay with your other apps, unless a guide is selected and the pointer is on it or on a ruler.
- Additional floating rulers, and their guides, are not saved when you quit.

</details>

## Help Linjal grow

- **Something is wrong, or missing?** [Open an issue](https://github.com/alkekengi/linjal/issues). Tell us your macOS version and how many displays you have.
- **You speak one of its 13 languages?** English, Italian, French, Romansh, German, Norwegian, Swedish, Polish, Russian, Greek, Turkish, Swahili and Hebrew. Romansh and Swahili most need a native reader. [Here is how](CONTRIBUTING.md#translations).
- **You write Swift?** [CONTRIBUTING.md](CONTRIBUTING.md) takes you from clone to running app in two commands.
- **It saved you a pixel?** A star helps other people find it.

## License

[Apache 2.0](LICENSE)
