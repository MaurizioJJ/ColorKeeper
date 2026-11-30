<p align="center"><img src="docs/icon.png" width="128" alt="Color Keeper icon"></p>

<h1 align="center">Color Keeper</h1>

<p align="center">
A small menu-bar app that keeps the color profile you chose on each display.<br>
When macOS swaps it for another one, Color Keeper puts yours back.
</p>

## Why

macOS sometimes replaces a display's color profile on its own: after a
system update, after you reconnect a monitor, or after sleep. Then the colors
look too dark, too warm or washed out, and nothing tells you why. You must open
**System Settings › Displays** and choose the profile again.

Color Keeper does that for you. It checks every display when one connects,
when the Mac wakes, and once a minute.

> **Disclaimer:** Color Keeper is a hobby project, written with a lot of help
> from AI ("vibe coded"). It is free and comes with no warranty. It changes
> only the color profile of your displays. To set a profile yourself in System
> Settings, first choose **Don't Manage This Display** in Color Keeper, or quit
> it; otherwise it puts its profile back within a minute.

## What you need

| | |
| --- | --- |
| Mac | Apple silicon or Intel |
| macOS | 14 Sonoma or later. Only macOS 27 is tested. |
| Disk space | About 1 MB |

## Install

1. Download [`Color-Keeper.dmg`](https://github.com/MaurizioJJ/ColorKeeper/releases/latest/download/Color-Keeper.dmg)
   (all versions: [Releases page](https://github.com/MaurizioJJ/ColorKeeper/releases)), open
   it, and drag **Color Keeper** into **Applications**.
2. Open it from Applications. macOS says it cannot check the app, because the
   app is not notarized by Apple. Click **Done**, then open **System Settings ›
   Privacy & Security**, scroll down, and click **Open Anyway**.
3. At the first start, Color Keeper asks which profile external displays must
   keep. **sRGB** suits most monitors. Choose **No default** if you want to set
   each display yourself.

**Build from source instead** (needs the Xcode Command Line Tools,
`xcode-select --install`):

```sh
git clone https://github.com/MaurizioJJ/ColorKeeper.git
cd ColorKeeper
./Scripts/package-app.sh
```

The script runs the checks, builds the app, installs it to
`/Applications/Color Keeper.app` and opens it. A build from source does not ask
at the first start: it uses sRGB as the default for external displays.

## Use

Click the palette icon in the menu bar.

1. **Each display** shows its name and its profile now. Under **Keep**, choose:
   - **Default**: the profile for all external displays (see step 2).
   - A profile: this display always keeps that profile.
   - **Don't Manage This Display**: Color Keeper leaves it alone.
2. **Default for External Displays** sets the profile for every external
   display that has no choice of its own. Choose **None** to manage only the
   displays you set.
3. **Last fix** shows the last time Color Keeper put a profile back.
4. **Open at Login** starts Color Keeper with your Mac.

The built-in screen of a MacBook or iMac, Sidecar (an iPad used as a display)
and AirPlay displays are left alone, unless you choose a profile for them under
**Keep**. The menus list only display (RGB monitor) profiles.

## How it works

- Color Keeper uses Apple's ColorSync framework, the same setting as
  **System Settings › Displays › Color profile**.
- It checks when a display connects or changes, when the Mac wakes, and every
  60 seconds.
- If a chosen profile file is deleted, Color Keeper skips that display.
- If a display does not keep the profile after three tries, Color Keeper stops
  trying until the display reconnects or you change its choice.
- **Privacy:** Color Keeper sends nothing over the network.

## Build and test

```sh
swift run ColorKeeperChecks   # checks for the rule that decides which profile a display keeps
swift build                   # debug build
```

| File | Contents |
|------|----------|
| `Sources/ColorKeeperCore/Rules.swift` | The rule: which profile each display keeps |
| `Sources/ColorKeeper/main.swift` | The menu-bar app |
| `Sources/ColorKeeperChecks/main.swift` | The checks |
| `Packaging/Info.plist` | App bundle settings |
| `Scripts/package-app.sh` | Build, sign and install. `COLORKEEPER_OUTPUT=<folder>` builds the download version. |
| `Scripts/make-icon.swift` | Draws the app icon |

## Updates

The app checks the GitHub releases once a day. When a new version is available, the menu shows **Install Update**. Click the menu-bar icon for these controls:

- **Check for Updates** checks now and asks before it installs.
- **Update Automatically** installs new versions without asking. The app then restarts. It is off by default.

An update downloads the release DMG, checks that it holds this app with a valid signature, replaces the app in its folder, and restarts it. Only the downloaded app checks for updates. An app built from source does not.

Versions before 1.0.1 cannot update themselves. Install 1.0.1 by hand once.

## Permissions after an update

Color Keeper needs no special permission. It is not notarized by Apple, so
after **every update** macOS may ask again whether it can run. Click **Open
Anyway** in **System Settings › Privacy & Security** again.

## What it puts on your Mac

- The app: `/Applications/Color Keeper.app` (about 1 MB).
- Your choices: `~/Library/Preferences/io.github.mauriziojj.colorkeeper.plist`.
- If you turn on **Open at Login**, macOS lists it under **System Settings ›
  General › Login Items**.

## Uninstall

1. Click the palette icon, turn off **Open at Login**, then choose **Quit**.
2. Drag **Color Keeper** from Applications to the Bin.
3. Optional: run `defaults delete io.github.mauriziojj.colorkeeper` in Terminal
   to remove your choices.

The displays keep the last profile Color Keeper set. To change it, open
**System Settings › Displays** and choose another **Color profile**.

## Support

Color Keeper is free. If it helps you, you can buy me a coffee:

<a href='https://ko-fi.com/W2T22BGQGD' target='_blank'><img height='36' style='border:0px;height:36px;' src='https://storage.ko-fi.com/cdn/kofi6.png?v=6' border='0' alt='Buy Me a Coffee at ko-fi.com' /></a>

## License

MIT, Copyright (c) 2026 MaurizioJJ. See [LICENSE](LICENSE). Color Keeper is not affiliated with Apple.
