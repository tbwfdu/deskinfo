# DeskInfo demo script (about 90 seconds)

Prepare: a clean desktop with a neutral wallpaper, no personal files, Dock hidden. Use a test
Mac or a test user with no real names, tenants or hostnames visible. Quit DeskInfo first.

| Time | Action | Say |
|---|---|---|
| 0:00 | Show the empty desktop | "This is a normal Mac desktop." |
| 0:08 | Open DeskInfo from Applications | "DeskInfo is a BGInfo style overlay for macOS." |
| 0:15 | Overlay appears top right | "It sits above the wallpaper and below the Finder icons, and ignores clicks." |
| 0:25 | Drag a Finder window across the desktop | "It stays out of the way, and shows on every display and Space." |
| 0:35 | Click the menu bar icon | "The menu bar popover has a live copy, a switch to show or hide it, Refresh and Copy." |
| 0:45 | Open Settings, Content page | "Add, reorder and hide lines. Values use tokens such as the computer name, serial and IP." |
| 1:00 | Add a CPU bar field | "Bars, rings and sparklines show CPU, memory, disk and network." |
| 1:10 | Appearance page, change position and panel style | "Font, colours, glass or dark panel, and position are all adjustable." |
| 1:20 | General page, enable Launch at login | "It can start at login." |
| 1:28 | Show deploy/workspace-one-custom-settings.xml | "Admins can push the same settings with a Workspace ONE UEM custom settings profile." |

Record (run in your own Terminal, stop with Ctrl-C):

    screencapture -v docs/demo.mp4

Keep `docs/demo.mp4` out of git if it is over 20 MB.
