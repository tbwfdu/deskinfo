# DeskInfo

DeskInfo draws live system information (computer name, user, OS, serial number, IP address,
CPU, memory, disk and more) on your Mac desktop, in the style of Windows BGInfo. The text sits
above the wallpaper and below your Finder icons, ignores clicks, and appears on every display
and every Space. It refreshes on a timer, on network changes, on wake and on user switch.

![DeskInfo overlay on a clean desktop](docs/screenshots/001-overlay.png)

## Who it is for

- IT admins who want a support-friendly overlay (host name, serial, IP, asset tag) on managed
  Macs, configured through Workspace ONE UEM or another MDM.
- Anyone who wants a customisable system information display on their own desktop.

## Requirements

- macOS 13 (Ventura) or later. Liquid Glass styling is used on macOS 26 and later; older
  versions fall back to system materials.
- To build from source: Xcode 15 or later, or matching Command Line Tools.

## Install

1. Download `DeskInfo-<version>.zip` (or `.dmg`) from the Releases page of this repository.
2. Open it and drag `DeskInfo.app` to `/Applications`.
3. Open DeskInfo. If macOS warns that the app is from an unidentified developer, right-click the
   app, choose Open, then confirm. Builds that are not notarised need this once.

For managed fleets, see "Deploying with Workspace ONE UEM" below.

## First-time setup

1. Open DeskInfo. It has no Dock icon; look for its icon in the menu bar.
2. The overlay appears at the top right of each display with a default set of lines.
3. Click the menu bar icon, then Settings, to change the lines, appearance and position.
4. Turn on "Launch at login" on the General page if you want it to start automatically.

## Screenshots

The menu bar menu: show or hide the overlay, refresh, copy the information and open Settings.

<img src="docs/screenshots/002-popover.png" width="520" alt="DeskInfo menu bar menu">

Settings, Content: choose, reorder and edit the lines. A live preview sits above the list.

<img src="docs/screenshots/003-settings-content.png" width="620" alt="DeskInfo settings, Content page">

Settings, Appearance: fonts, colours, shadows and panel style.

<img src="docs/screenshots/004-settings-appearance.png" width="620" alt="DeskInfo settings, Appearance page">

(The screenshots use example values only.)

## How to use it

Use the menu bar popover to switch the overlay on or off, refresh, copy the information to the
clipboard or open Settings. The sections below describe what Settings offers.

## Menu bar and settings

The menu bar icon opens a glass popover with a live copy of the info, a "Show on desktop" switch,
Refresh, Copy and Settings. The icon is filled while the desktop overlay is on. If you hide the
icon, opening DeskInfo again from Finder or Spotlight brings up Settings.

Settings has three pages, with a live preview of the overlay on Content and Appearance:

- **Content**: add, remove, reorder (drag) and hide lines. Each line has a label and a value, and
  the value can hold any `%token%`. "Template" shows the generated string for an MDM profile.
- **Appearance**: font, weight, size, line spacing, colours, shadow; panel style (None, Glass,
  Clear, Dark) with tint, opacity and corner radius; position and margin.
- **General**: displays, refresh interval, menu bar icon, launch at login, reset.

Liquid Glass is used for the settings window, the popover and the overlay panel on macOS 26 and
later. On macOS 13 to 15 the same surfaces fall back to system materials.

## Build and run

Requires Xcode 15+ or matching Command Line Tools. Build outputs go to `build/` (app bundle) and
are not committed. The release artifacts described in `READINESS_REPORT.md` go to `dist/`.

```bash
# Quick dev loop (no bundle, so no login item; settings live under the "DeskInfo" domain)
swift run

# Proper app bundle, ad hoc signed, in build/DeskInfo.app
./scripts/build-app.sh
open build/DeskInfo.app

# Open in Xcode for debugging
open Package.swift
```

Change the bundle ID in `Support/Info.plist` (currently `net.dropbearlabs.DeskInfo`) before
distributing. The MDM payload's `PayloadType` must match it.

## Icons

The menu bar glyph is drawn in code (`MenuBarIcon.swift`). The app icon is `Support/AppIcon.icns`,
also drawn in code; regenerate it after editing the artwork with `swift scripts/make-icon.swift`
from the repo root. `build-app.sh` copies it into the bundle.

## Template

Tokens use `%name%`. A tab (or a literal `\t`) splits a line into label and value columns, like
BGInfo. `\n` also works, which helps when the template comes from an MDM console. Unknown tokens
are left as-is so typos show up on screen.

| Token | Value |
|---|---|
| `%computer_name%` `%hostname%` `%local_hostname%` | Sharing name, BSD host name, Bonjour name |
| `%user%` `%full_name%` | Console user |
| `%os%` `%os_version%` `%os_build%` | e.g. macOS Sequoia 15.2 (24C101) |
| `%model%` `%serial%` `%cpu%` `%cores%` `%memory%` | Hardware |
| `%interfaces%` | One row per network interface, such as `Wi-Fi (en0):` and its address. Choose and rename interfaces with the Network button on the Content page. Put it on its own line; the whole line is replaced |
| `%ip%` `%ip_detail%` `%ipv6%` | All IPv4 (VPN `utun` included), with interface, global IPv6 |
| `%primary_interface%` `%primary_ip%` `%mac%` | From the system's primary IPv4 route |
| `%cpu_usage%` `%cpu_user%` `%cpu_system%` `%load_avg%` | CPU in use over a quarter-second sample taken at each refresh, and load average |
| `%memory_used%` `%memory_free%` `%memory_used_percent%` `%swap_used%` | Memory counted like Activity Monitor (app + wired + compressed); `%memory%` stays the installed total |
| `%disk_free%` `%disk_total%` | Startup volume |
| `%boot_time%` `%uptime%` `%timezone%` `%timestamp%` | Time |
| `%anything%` | Any key in the `customFields` dictionary |

### Refresh cost

Values refresh on two timers. The slow one (`refreshInterval`) gathers names, addresses, storage size and time. The live one (`liveRefreshInterval`) reads CPU, memory, load, swap and network counters, which are single system calls, and uses the difference between consecutive CPU snapshots instead of sleeping to take a sample. Measured on an M-series Mac (14 cores), per call: slow collection about 9.5 ms of CPU, live collection about 1 ms, rebuilding the rows 0.07 ms. Averaged, that is roughly 0.15% of one core at a 1 second live interval and 0.05% at 5 seconds. Drawing the overlay is not included; check it in Activity Monitor on your own hardware.

### Charts

A value that is exactly `%bar:metric%`, `%ring:metric%` or `%spark:metric%` draws a chart in the value column, followed by the percentage. Use **Add Field** in Settings, or type it in the template, for example `CPU:\t%bar:cpu_usage%`. A line with no label spans both columns.

Metrics: `cpu_usage`, `cpu_user`, `cpu_system`, `load` (one-minute load per core), `memory_used_percent`, `disk_used_percent`, `net_down`, `net_up`. Network charts scale to the busiest point in the period (100 KB/s minimum) and show the speed instead of a percentage; `%net_down%` and `%net_up%` give the speed as text. Throughput counts physical interfaces (VPN tunnels are skipped to avoid double counting) and follows the interface selection.

`%cpu_cores%` is a block token like `%interfaces%`: it replaces its line with one bar per logical core. An unknown metric stays as visible text, like any unknown token.

Bars and rings are drawn with shapes. Sparklines use Swift Charts (macOS 13+). The live loop (below) feeds the history: its readings are averaged and recorded every 10 seconds, and 24 hours are kept in `~/Library/Application Support/DeskInfo/history.json` (saved every 5 minutes and on quit), so history survives a relaunch. `chartHistory` picks the period a sparkline shows. **Clear History** in the Charts card deletes the file and the in-memory samples, and Reset Content and Appearance does the same; expired samples are also dropped from the file as soon as the app launches. Time passes left to right, so a short history sits at the right edge. The Settings preview shows a sample wave instead.

## Preference keys

All settings are UserDefaults in the app's domain, so a configuration profile overrides them and
the matching controls are disabled in the Settings window.

| Key | Type | Default |
|---|---|---|
| `template` | string | see `Settings.swift` |
| `customFields` | dict of string | empty |
| `fontName` / `fontSize` | string / real | Menlo / 13 |
| `textColor` / `labelColor` | `#RRGGBB` | `#FFFFFF` / `#BBBBBB` |
| `shadow` / `labelShadow` | bool (values / labels) | true |
| `panelStyle` | `none` `glass` `clearGlass` `dark` | `glass` (see note below) |
| `tintColor` / `tintStrength` | `#RRGGBB` / real 0 to 1 | `#000000` / 0.35 |
| `cornerRadius` | real | 18 |
| `backgroundOpacity` | real 0 to 1, used by the `dark` style | 0.35 |
| `labelFontName` / `labelFontWeight` / `labelFontSize` | string / weight / real (empty or 0 = same as values) | same as values |
| `fontWeight` | `regular` `medium` `semibold` `bold` | `regular` |
| `lineSpacing` | real points | 3 |
| `outlineColor` / `outlineWidth` (values), `labelOutlineColor` / `labelOutlineWidth` (labels) | `#RRGGBB` / real points (0 = off, max 6) | `#000000` / 0 |
| `overlayVisible` | bool | true |
| `interfaces` | array of BSD names, for example `en0`; unset shows all | unset |
| `interfaceLabels` | dict of BSD name to row label, for example `en0` = `Wi-Fi:` | empty |
| `position` | `topLeft` `topRight` `bottomLeft` `bottomRight` `center` | `topRight` |
| `margin` | real | 24 |
| `panelMinWidth` / `panelMinHeight` | real points, 0 = automatic | 0 |
| `labelColumnWidth` / `valueColumnWidth` | real points, minimum column width, 0 = automatic | 0 |
| `chartColor` | `#RRGGBB` | `#32D74B` |
| `chartWidth` / `chartHeight` | real points (40 to 400 / 4 to 40) | 120 / 12 |
| `chartHistory` | sparkline period in minutes (1 to 1440; the editor offers 5, 15, 60, 360, 1440) | 60 |
| `chartAlerts` | bool, amber above 75% and red above 90% | true |
| `screens` | `all` / `primary` | `all` |
| `refreshInterval` | real seconds (min 5): names, addresses, disk size, time and other slow values | 60 |
| `liveRefreshInterval` | real seconds (1 to 60): CPU, memory, load, swap, network speed, charts | 5 |
| `launchAtLogin` | bool | unset (user choice) |
| `allowUserSettings` | bool | true |
| `showMenuBarIcon` | bool | true |

A profile written before `panelStyle` existed keeps its look: `backgroundOpacity` above 0 gives a
dark panel and an explicit 0 gives no panel. With neither key set, the default is now glass.

The Content page also stores its rows under a `fields` key (JSON), used only to remember hidden
lines. The `template` key stays the source of truth, so MDM and `defaults write` still work.

Local testing without MDM:

```bash
defaults write net.dropbearlabs.DeskInfo position bottomLeft
defaults write net.dropbearlabs.DeskInfo backgroundOpacity -float 0.4
```

## Deploying with Workspace ONE UEM

1. Get a Developer ID Application and Developer ID Installer certificate, and store notarytool
   credentials: `xcrun notarytool store-credentials deskinfo-notary`.
2. Build the package:
   ```bash
   SIGN_ID="Developer ID Application: Peter Lindley (ZV33P8H324)" \
   INSTALLER_ID="Developer ID Installer: Peter Lindley (ZV33P8H324)" \
   NOTARY_PROFILE=deskinfo-notary \
   UNIVERSAL=1 ./scripts/build-app.sh
   ```
   The pkg installs the app to `/Applications`, adds a LaunchAgent so it starts for every user
   at login, and starts it immediately for the logged-in user.
3. Upload `build/DeskInfo-<version>.pkg` as an internal macOS app.
4. Push `deploy/workspace-one-custom-settings.xml` as a Custom Settings profile.
5. Optional: add a Managed Login Items payload (Service Management) with a Team Identifier rule
   so users get no "background item added" notification and can't disable the agent.

The LaunchAgent relaunches the app if it crashes but not if the user quits it from the menu. The
app enforces a single instance, so the agent and the in-app login item can coexist.

## Known limits

- Hidden behind full-screen apps and while a full-screen Space is active, which matches BGInfo.
- Not shown at the login window; it is a per-user agent.
- No Wi-Fi SSID token. Reading the SSID on macOS 14+ needs Location Services consent.
- `%mac%` reports what the interface currently uses, which may be a private Wi-Fi address.
- macOS marketing names are mapped up to 26 (Tahoe); later versions show the number only.

## Support and license

Report problems or ask questions by opening an issue on the GitHub repository `tbwfdu/deskinfo`.

License: no license file is present in this repository yet, so no reuse rights are granted. Add a
`LICENSE` file before publishing broadly.
