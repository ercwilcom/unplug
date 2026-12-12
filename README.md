# Unplug

A macOS menu bar app that ejects your external disks: all at once, one at a
time, or on its own before the Mac sleeps (and mounts them again on wake).
When a disk will not let go, it says which app is holding it.

Free and open source (MIT). macOS 14 or later.

## Use

- **Eject All** — menu, or ⌃⌥⌘E from anywhere.
- Click a disk to eject it. If it is busy, the menu names the app and offers
  **Quit … and Eject**.
- **Eject Disks on Sleep** — on by default. Disk images are left alone.
  **Keep Mounted on Sleep** lists drives to skip.

Unplug never asks for an administrator password, so processes owned by root
(Spotlight, Time Machine) are reported as "a system process" rather than named.

## Build

```bash
./build.sh --run      # builds Unplug.app here and opens it
.land/gate.sh         # lint + tests (tests attach and remove small disk images)
swift run unplugctl list
```
