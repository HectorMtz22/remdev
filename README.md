# Live Wallpaper

Native macOS tools for using your own videos as live wallpapers, screen savers
and lock-screen backgrounds. Written in Swift with AppKit and AVFoundation, with
no third-party libraries.

| Project | What it does |
| --- | --- |
| [`LiveWallpaper/`](LiveWallpaper/) | Menu-bar app that plays a looping video behind your desktop icons |
| [`LiveLockscreen/`](LiveLockscreen/) | Screen saver (`.saver`) that plays a looping video |
| [`replace-wallpaper.sh`](replace-wallpaper.sh) | Script that swaps a downloaded macOS aerial for your own video |

## Features

- **Multiple displays, one decoder.** All displays share a single video
  pipeline, decoded at the size of the largest active display rather than the
  video's native resolution.
- **Saves energy automatically.** Playback pauses at 20% battery or less, in Low
  Power Mode, under serious thermal pressure, and after a configurable idle time
  (off, 2, 5 or 10 minutes).
- **Pauses behind other apps.** Optionally pause whenever another app is in
  front, with per-app control.
- **Handles sleep and wake.** The video pipeline is torn down when the Mac or its
  displays sleep and rebuilt on wake.
- **One video everywhere.** Optionally use the same video as your screen saver
  and lock screen.
- **Opens at login**, if you want it to.

## Requirements

- Apple silicon Mac with macOS 14 or later
- Xcode Command Line Tools (`xcode-select --install`)
- Optional: [ffmpeg](https://ffmpeg.org) (`brew install ffmpeg`), for converting
  videos to the aerial format. `replace-wallpaper.sh` requires it.
- Optional: Xcode, for running the tests (see [How it works](#how-it-works))

## Install

```bash
git clone https://github.com/HectorMtz22/remdev.git
cd remdev
bash LiveWallpaper/build.sh
open LiveWallpaper/build/LiveWallpaper.app
```

The app has no Dock icon. Click the play icon in the menu bar and choose
**Select Video...** to start.

The build is signed ad hoc for local use. It isn't notarized.

## Lock screen

**Also Set as Lock Screen** works by replacing the video file of your active
macOS aerial wallpaper. Before you turn it on, choose an aerial in
**System Settings > Wallpaper** and let it finish downloading.

> [!WARNING]
> This changes files that macOS manages, so a system update may undo it or break
> it. The original is saved next to the aerial as `<id>.mov.bak` in
> `~/Library/Application Support/com.apple.wallpaper/aerials/videos`. To restore
> it, first turn **Also Set as Lock Screen** off so the app leaves it alone,
> then copy the saved backup over the `.mov` file.

If the video doesn't play on the lock screen, try **Convert to Aerial Format
(ffmpeg)**, which is experimental. After turning it on, turn **Also Set as Lock
Screen** off and on again to convert the current video.

## Screen saver only

To use the screen saver without the menu-bar app:

```bash
bash LiveLockscreen/install.sh video.mp4     # build and install
bash LiveLockscreen/set-video.sh other.mp4   # change the video later
```

Use an `.mp4` or `.mov` file, then select **Live Lockscreen** in
**System Settings > Screen Saver**.

## How it works

Many signals can ask playback to stop: sleep, displays turning off, power, idle
time, other apps and the user. `PlaybackCoordinator` collects them and makes a
single decision: play, pause or tear down. Sleep and screen-off always win, and
a manual pause stays in effect until you resume.

The coordinator and its policies depend only on Foundation, so they can be
tested without launching the app. The tests use XCTest, which comes with Xcode
but not with the Command Line Tools:

```bash
cd LiveWallpaper
swift test
```

## License

[MIT](LICENSE)
