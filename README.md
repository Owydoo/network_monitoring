# WifiMonitor

**English** | [Français](README.fr.md)

A tiny macOS menu bar app that tells you at a glance whether your connection is **good**, **unstable** or **down**. Built for working on the move (trains!) with near-zero energy impact.

| Menu bar | Open panel |
|---|---|
| ![Menu bar](docs/screenshots/menubar.png) | <img src="docs/screenshots/popover-en.png" alt="Open panel" width="332"> |

## Features

| Dot | Menu bar | Meaning |
|---|---|---|
| 🟢 | `42 ms` | Good connection |
| 🟠 | `310 ms` | Unstable: ≥ 20 % loss, median latency > 250 ms, or weak signal |
| 🔴 | `Down 1:23` | No Internet access or no network, with the outage duration |

Click it to open the details panel: latency, packet loss, Wi-Fi signal, SNR, link rate, channel, live traffic and a latency chart of the last minutes.

- Detects the classic "connected to Wi-Fi but no Internet" case (train and hotel Wi-Fi).
- Adjustable probe interval (5, 10 or 30 s).
- English and French interface, following the system language.

The app has no Dock icon: it only lives in the menu bar.

To force a language without changing your Mac's: **System Settings → General → Language & Region → Applications**, add WifiMonitor and pick a language.

## How it works

- **Latency probe**: opens a TCP connection to `1.1.1.1:443` (falls back to `8.8.8.8`) every 5, 10 or 30 s. No data is sent, about 400 bytes per probe.
- **System events** (CoreWLAN, `NWPathMonitor`, wake from sleep): immediate probe when the network or access point changes, and no probe at all while there is no network.
- **Wi-Fi details** are read every second **only** while the panel is open.
- Around 1 % CPU at most, about 300 KB of traffic per hour at the 5 s interval.

Thresholds can be tuned at the top of `WifiMonitor/WifiMonitor.swift`.

## Requirements

- macOS 14 (Sonoma) or later

## Installation

### 1. Download

1. Download `WifiMonitor.zip` from the [Releases](https://github.com/Owydoo/network_monitoring/releases/latest) page.
2. Unzip it (double-click) and drag `WifiMonitor.app` into your **Applications** folder.

### 2. Allow the app to open

The app is not notarized by Apple, so macOS blocks it on first launch ("Apple could not verify…"). To allow it:

1. Double-click `WifiMonitor.app`, then click **Done** in the warning.
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the **Security** section: next to "WifiMonitor was blocked…", click **Open Anyway**.
4. Confirm with **Open Anyway** and your password or Touch ID.

You only need to do this once. Alternatively, in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/WifiMonitor.app
```

### 3. Allow Location access (to show the network name)

Since macOS 14, apps need Location access to read the Wi-Fi network name (SSID). WifiMonitor never uses your location: it only reads the network name.

- On first launch, macOS asks for it: click **Allow**.
- If you dismissed it: **System Settings → Privacy & Security → Location Services**, and turn on **WifiMonitor**.

Without this permission, everything works except that the network name is hidden.

### 4. Start it

- Launch it from Spotlight (⌘ Space, type "WifiMonitor") or from the Applications folder.
- Quit it with the **Quit** button in the panel.
- To start it automatically: **System Settings → General → Login Items**, add WifiMonitor.

## Build from source

Requires Xcode 15 or later.

```bash
git clone https://github.com/Owydoo/network_monitoring.git
cd network_monitoring
xcodebuild -scheme WifiMonitor -configuration Release -derivedDataPath build
open build/Build/Products/Release/WifiMonitor.app
```

Or open `WifiMonitor.xcodeproj` in Xcode and run with ⌘R.

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). After editing `project.yml`, regenerate it with `xcodegen generate`.

UI strings live in `WifiMonitor/Localizable.xcstrings` (English source, French translation), editable in Xcode.

### Screenshots

Launch with `WIFIMONITOR_SNAPSHOT=1` to hide the network name in the panel:

```bash
WIFIMONITOR_SNAPSHOT=1 build/Build/Products/Release/WifiMonitor.app/Contents/MacOS/WifiMonitor -AppleLanguages "(en)"
```

## Uninstall

Quit the app (**Quit** button in the panel), then delete `WifiMonitor.app`.
