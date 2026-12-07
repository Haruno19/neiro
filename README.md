# neiro

Draws your own menu bar background: a blur of the wallpaper, like the native one, with a color of
your choice on top. Use it to get a much darker menu bar, or any tint. On every display, at the right
height (including notched screens). No Dock icon or menu bar item: just a background process, a
config file and a CLI.

## Setup

Turn off **System Settings › Menu Bar › Show menu bar background**. neiro takes its place, and the
native background would cover it.

With Homebrew (builds from source, needs Xcode):

```bash
brew install haruno19/tap/neiro
neiro install
```

Or from a clone:

```bash
make install
```

This builds a Release copy, puts it in `/Applications/neiro.app`, and registers it to run now and at
every login (a per-user LaunchAgent at `~/Library/LaunchAgents/com.haru.neiro.plist`).

To get the `neiro` command on your PATH:

```bash
sudo make link
```

## Use

```bash
neiro style glass       # glass (Liquid Glass, closest to native), frosted, or none
neiro color '#000000'   # or #rgb; quote it, since an unquoted # can start a comment
neiro opacity 0.5       # of the color: 0 to 1, or a percentage such as 50%
neiro status            # config values, login item, running or not
neiro uninstall         # stop it and remove it from login
```

Or edit `~/.config/neiro/config` directly; a running neiro applies it as soon as you save:

```ini
style = glass
color = #000000
opacity = 0.5
```

`opacity 0` with `glass` gives a plain glass bar, close to the native background.
`style none` with `opacity 0` hides neiro entirely.

## How it works

One click-through window per menu bar, sitting one level below it: above every normal window,
behind the menu bar's text and icons. Since the menu bar only ever sits over the wallpaper, the
window's blur is a blur of the wallpaper, and the tint goes on top.

The window is left out of Mission Control, full-screen Spaces and window cycling.

## How it stays light

- AppKit only, no SwiftUI, no storyboard. The CLI path exits before the app starts.
- The window server does the blur and compositing. The tint is a bare layer color, no bitmap; this
  process does no drawing after setup.
- No timers or polling. It wakes only for a display change or a config change (kqueue).
- Measured: ~14 MB footprint, 0% CPU when idle.
- A lock file keeps one instance; launchd restarts it after a crash, not after a clean exit.

## Notes

- The menu bar's text color follows the wallpaper, not neiro. A dark tint on a light wallpaper can
  leave dark text on a dark bar.
- `glass` needs macOS 26 or later; earlier versions get `frosted`.
- Coming from the earlier wallpaper version: each Space gets its original wallpaper back the first
  time you switch to it, and the tinted copies in `~/Library/Application Support/neiro/wallpapers` are
  deleted once no Space uses them (see `LegacyWallpapers.swift`, which can go after that).
- Opening `Neiro.xcodeproj` and pressing Run starts neiro from Xcode for debugging. Stop the installed
  copy first (`launchctl bootout gui/$(id -u)/com.haru.neiro`), or the Xcode one exits right away
  because one is already running.
- The bundle ID and LaunchAgent label are `com.haru.neiro`; change both in the project settings and
  `CLI.swift` if you want another.
