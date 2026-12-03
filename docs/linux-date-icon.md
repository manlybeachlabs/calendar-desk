# The date icon on Linux: what each desktop needs

The Calendar window shows today's weekday and day on its dock or taskbar icon, in light or dark colours. The desktop shows the icon named in the `.desktop` file of the window (`FFPWA-<id>.desktop`, made by Firefox PWA). Calendar Desk replaces that picture by itself every day and when the colours change, without closing the window. Every second it looks at the date (so a midnight, or a wake from sleep, shows within seconds).

## What was measured

Each trial ran the real app (clock set 25 to 30 seconds before midnight) on a virtual screen, with the Calendar window's naming, and polled the taskbar picture. Time is from the app's clock reaching midnight to the picture changing (about 0.5 seconds of measuring error).

| Desktop | Way that works | Measured |
| --- | --- | --- |
| GNOME 46 (Ubuntu 24.04, dock) | same icon name; the new SVG is written to a temporary file and renamed over the old one; the icon theme folder and the `.desktop` file are touched | 4 to 9 s (light), 9 s (dark) |
| GNOME 46 (Fedora 40, dash in the Overview) | same | 9 s (light), 13 s (dark) |
| KDE Plasma 5.27 | a new icon name each day in the `.desktop` file (`Icon=FFPWA-<id>-<date>`); the plain name stays as well | 3 s (light and dark); 7 of 7 tries |
| Cinnamon 6.0 | as GNOME, then the shell is asked to look again (`org.Cinnamon.Eval`: `Gtk.IconTheme.get_default().rescan_if_needed()`) | 1 s (light and dark) |

## What did not work

* Overwriting the icon file in place, on any desktop: no change.
* GNOME: a new icon name in the `.desktop` file (the running window keeps the old name); touching only the icon folder or only the `.desktop` file.
* KDE Plasma: the same icon name, with or without rebuilding the service cache; the `KIconLoader` change signal alone worked 3 times in 5.
* Cinnamon: a new icon name; waiting longer (40 s).

## Limits

KDE Plasma 6 and Linux Mint itself were not run: Plasma 5.27 (Ubuntu 24.04) and Cinnamon 6.0 (the desktop of Linux Mint, without its theme) were. A desktop with no taskbar icon refresh (for example a shell that never re-reads the theme) shows the new picture after the next theme refresh or a restart of the Calendar window.
