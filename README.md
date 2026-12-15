# Unplug

<img src="design/icon/blue.png" alt="Unplug icon" width="96">

**Eject all your external disks with one click, and stop seeing "Disk Not Ejected Properly".**

Unplug sits in your Mac's menu bar. Before you pull out a cable or put your laptop in
your bag, click the eject icon and choose **Eject All**. When a disk refuses to eject,
Unplug tells you which app is still using it, instead of just saying the disk is "in use".

It also works on its own: before your Mac goes to sleep, Unplug safely ejects your
external disks, and brings them back when it wakes up.

Free and open source. I made it myself with [Claude Code](https://claude.com/claude-code).

## Download

**[Download Unplug](https://github.com/ercwilcom/public/releases/download/latest-unplug/Unplug.dmg)**
for macOS 14 Sonoma or later, on Apple Silicon or Intel Macs.

Open the downloaded file and drag Unplug into Applications. The app is signed and
checked by Apple, so it opens without warnings. When it starts, an eject icon appears
in your menu bar; there is no window and no Dock icon.

Unplug checks for updates once a day and asks before installing one. You can also choose
**Check for Updates…** in its menu.

### Why download my build instead of building it yourself

You can always build Unplug from this code. Downloading my build gets you:

- **An app Apple has checked.** It is signed with my Apple developer ID and notarized,
  so macOS opens it without warnings and would refuse it if anyone tampered with it.
- **Updates.** Bug fixes, and fixes for new macOS versions when they change how disks work.
  Every update is signed, and Unplug refuses to install one that isn't.
- **One app for every Mac.** The same download runs on Apple Silicon and Intel.
- **Nothing to set up.** No Xcode, no developer tools, no command line.

Either way, it's the same code, it costs nothing, and it collects nothing about you.

## How to use it

- **Eject everything:** click the eject icon in the menu bar and choose **Eject All**,
  or press **⌃⌥⌘E** (Control-Option-Command-E) from anywhere.
- **Eject one disk:** click its name in the menu.
- **When a disk won't eject:** the menu shows which app is holding it, for example
  "In use by Preview", and offers **Quit Preview and Eject**. If the app has unsaved
  work, it will ask you first.
- **When your Mac sleeps:** **Eject Disks on Sleep** is on to start with. Turn it off in
  the menu, or use **Keep Mounted on Sleep** to leave particular disks alone. Disk
  images (.dmg files you've opened) are never touched.
- **Notifications:** Unplug tells you when a disk is safe to unplug, or why it couldn't
  be ejected. If you don't see them, allow Unplug in System Settings › Notifications.
- **Start automatically:** choose **Open at Login** in the menu.

## What it doesn't do

- It never asks for your password. That means it can't name system processes such as
  Spotlight or Time Machine; it says "a system process" instead.
- It doesn't eject network drives.

## Privacy

Unplug works entirely on your Mac and collects nothing. The only thing it fetches is the
once-a-day update check, which reads a small file from GitHub.

## For developers

Unplug is written in Swift. Its one dependency is [Sparkle](https://sparkle-project.org) for updates,
which `build.sh` downloads and checks on first build.

```bash
./build.sh --run          # build Unplug.app here and open it
.land/gate.sh             # lint and tests (the tests create and remove small disk images)
swift run unplugctl list  # the same disk engine, from the terminal
```

`./release.sh` builds the signed, notarized download; see [DISTRIBUTION.md](DISTRIBUTION.md).

MIT licence.
