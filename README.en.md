<div align="center">

<img src="Assets/Mascot/png/mycss-feliz-512.png" width="140" alt="The MycSs mascot">

# MycSs

### Your music, finally worthy of your Mac.

Synced lyrics, **word by word**, when you lock the screen, and a **living notch** that gathers your music, your alerts and your everyday tools.

![Version](https://img.shields.io/badge/version-0.2.5-FFD400?style=flat-square)
![macOS](https://img.shields.io/badge/macOS-15%2B-0B0B0F?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-3A3A46?style=flat-square)
![Free](https://img.shields.io/badge/price-free-3A3A46?style=flat-square)

**[Install](#install-in-a-minute)** · [What it does](#what-it-does) · [Questions](#frequently-asked-questions) · [Español](README.md)

</div>

---

## Install in a minute

```bash
brew tap frenkiieeee/mycss https://github.com/frenkiieeee/MycSs
brew install --cask mycss
```

Rather have a single command without Homebrew? `curl -fsSL https://raw.githubusercontent.com/frenkiieeee/MycSs/main/install.sh | bash`. Or the usual installer? Download the `.dmg` from [Releases](https://github.com/frenkiieeee/MycSs/releases) and drag MycSs to Applications.

> With Homebrew you are **always up to date**: `brew upgrade --cask mycss` brings each new version. If you want the latest from the main branch, install `mycss@nightly` and update it with `brew upgrade --cask --greedy-latest mycss@nightly`.

## What it does

### Play a song and lock your Mac

The lyrics appear in large type, **lit word by word** in time with the voice, with the cover, an elegant clock and an animated background that takes the colours of the album. There is nothing to set up: it works with **Spotify**, **Apple Music** and even with what plays in a **browser** tab (Chrome, Safari, Arc, Brave, Edge, Vivaldi, **Firefox and Zen**). It also opens as a screensaver with a shortcut (⌃⌥L).

### A notch that does much more than hide the camera

- **Music in sight**: cover and visualizer beside the notch, and the title when the song changes. Press it or point at it to open it and control what plays.
- **Alerts without noise**: notifications reach the notch at once. Decide app by app whether they show in the notch, in the system or in both, and go over the last ones in the "Notifications" widget, even after a restart.
- **Volume, brightness and keyboard light** with their own indicators, on the lock screen too.
- **Gestures**: slide two fingers over the cover to change the song, and up or down for the volume.
- **Launcher**: a tab with your apps, files, links and macOS Shortcuts, plus screenshot, dark mode, lock and keep the Mac awake.
- **Focus mode**: cycles of work and rest that hold your alerts until the break.
- **Tools**: calendar (create events by pressing the date), reminders, a timer that drops under the notch, battery and system, a clipboard with text and pictures, a quick note, a mirror with the camera and a shelf to drag files to.
- **It steps aside when it should**: with an app in full screen it hides until you point at it, and you can choose apps that keep it away.
- It works on **several displays** and on **Macs without a notch**: there it is a mini Dynamic Island inside the menu bar, always in sight, that grows with the music, an alert or the timer (or, if you prefer, it hangs from the top edge like a notch or floats under the bar).

<img src="Assets/Screenshots/notch-en.png" alt="The open notch: music and calendar, launcher, focus mode and note">

### Yours, to the last detail

Font, highlight effect, clock, backgrounds, animations, size and movement of the notch, how long it takes to open and close... Save it all as a **style**, see it in a live preview before applying it and go back with "Undo" whenever you want.

### At a glance

| | |
|---|---|
| **Lyrics** | Word by word, from several sources, with a colour theme taken from the cover |
| **Players** | Spotify, Apple Music and the browser, one click to go from one to another |
| **Notch** | Music, alerts, gestures, launcher, focus, volume, brightness, widgets and shelf |
| **Styles** | Four ready-made and the ones you create, with a preview |
| **Languages** | English and Spanish, following your Mac or the one you pick in General |
| **Privacy** | Everything on your Mac, no accounts and no analytics |
| **Price** | Free and open source (MIT) |

## First steps

1. Open MycSs: its icon appears in the menu bar.
2. Play music in Spotify, Apple Music or the browser. macOS asks for a permission the first time.
3. Lock the Mac (⌃⌘Q) or press **⌃⌥L** to see the lyrics without locking.
4. Open **Settings** from the menu bar and choose a style.

## Frequently asked questions

**Is it free?** Yes, and open source under the MIT licence.

**Does it work on my Mac?** It needs macOS 15 (Sequoia) or later. With a notch, it merges with the cut-out; without one (a MacBook without a notch or an external display), it is a mini Dynamic Island inside the menu bar, always visible (you can leave it invisible at rest, hanging from the top or as a floating island). To open it, point at it or use "Open the notch" in the MycSs menu.

**Why does macOS warn me when I open it?** MycSs is not notarized by Apple yet. With Homebrew or `install.sh` you will not see the warning; with the `.dmg`, the first time go to System Settings > Privacy & Security and press "Open Anyway".

**What about my privacy?** Everything happens on your Mac. Only the search for the lyrics goes out (title, artist and duration) and, when needed, the one for the cover. There are no accounts, analytics or background connections. The detail is [below](#privacy).

**Why can't it find the lyrics of a song?** Some are not in any source. MycSs tries several and, if there are none, it centres the cover.

**Can I see notifications in the notch?** Yes, if you grant Full Disk Access (macOS offers no other way). It is optional: without it, everything else works the same.

**How do I uninstall it?** `brew uninstall --cask --zap mycss`, or `./scripts/uninstall.sh`. It leaves nothing behind.

## Requirements

- macOS 15 (Sequoia) or later.
- Spotify, Apple Music or a browser with something playing.
- Any Mac: with a notch it merges with the cut-out; without one it is a mini Dynamic Island inside the menu bar, or hangs from the top or floats if you choose so (Notch › Look › "Screens without a notch").

## Every way to install it

### Homebrew (recommended: always up to date)

```bash
brew tap frenkiieeee/mycss https://github.com/frenkiieeee/MycSs
brew install --cask mycss
```

If your Homebrew asks because it is a third party tap: `brew trust frenkiieeee/mycss`.

- **Numbered versions**: `brew upgrade --cask mycss`. Each published version updates the cask by itself.
- **Main branch (`main`)**: `brew install --cask mycss@nightly`. It is rebuilt with every change and updated with `brew upgrade --cask --greedy-latest mycss@nightly`. It is the newest, and it can fail. You cannot have both at once.

### One command

```bash
curl -fsSL https://raw.githubusercontent.com/frenkiieeee/MycSs/main/install.sh | bash
```

It downloads the latest version, checks its sha256, copies it to `/Applications` and opens it. Options: `--version X.Y.Z`, `--prefix DIR`, `--from-source`. Read it before running it if you prefer: it is short.

### From the DMG

1. Download `MycSs-<version>.dmg` from the [Releases](https://github.com/frenkiieeee/MycSs/releases) page.
2. Drag **MycSs** to Applications.
3. The first time, open it, close the warning and go to **System Settings > Privacy & Security > "Open Anyway"**: the app is not notarized by Apple, which is why macOS warns. If it says that it is damaged, run `xattr -dr com.apple.quarantine /Applications/MycSs.app`.

### From the source

You only need the Xcode Command Line Tools (`xcode-select --install`), not Xcode.

```bash
git clone https://github.com/frenkiieeee/MycSs.git
cd MycSs
./build-app.sh        # builds MycSs.app
open MycSs.app
```

### Update and uninstall

- Update: `brew upgrade --cask mycss` (or `--greedy-latest` with `mycss@nightly`), or run `install.sh` again, or download the DMG from Settings > About (MycSs tells you when there is a new version, and "Check for updates" looks whenever you want). **After an update macOS may ask again** for Accessibility and Full Disk Access (the app is not notarized and its signature changes).
- Uninstall: `brew uninstall --cask --zap mycss`, or `./scripts/uninstall.sh`. It removes the app, its settings, its note, the cache and the logs.

## Permissions

MycSs asks for each permission **only when it needs it** and works without the optional ones.

| Permission | What for | When it is asked |
|---|---|---|
| Automation (Spotify, Music) | Reading the song and its position | The first time you play something. **Required** |
| Accessibility | Volume and brightness keys in the notch, the keyboard light shortcut and closing the system banner of the apps set to "Notch only" | When you turn on the notch's indicator. Optional |
| Automation (browsers) | Reading and controlling the tab that plays in Chrome, Safari and the like. Firefox and Zen ask for nothing | The first time MycSs reads an open browser (you can turn it off in General › Player). Optional |
| Full Disk Access | Showing the notifications of other apps in the notch | If you turn it on in Notch > Alerts. Optional |
| Calendars | Events in the calendar widget | When you open that widget. Optional |
| Reminders | The reminders widget | When you open that widget. Optional |
| Camera | The "Mirror" widget | The first time you press it. Optional |
| System audio | A visualizer that follows the real rhythm | If you turn on "follow the rhythm". Optional |

## Privacy

Everything happens on your Mac. The only things that go out are:

- The **search for the lyrics**: title, artist and duration of the song to [LRCLIB](https://lrclib.net), NetEase Cloud Music and QQ Music. Lyrics are kept in `~/Library/Caches/MycSs`; they are not redistributed.
- The **search for the cover** when the player does not give it: title and artist to the public catalogues of Deezer and Apple. They are kept in `~/Library/Caches/MycSs/Covers2`.
- With the browser turned on, the **icon of the page** that plays is downloaded from that same site, without cookies. Lyrics are searched for a tab only when the page names the artist (music sites do); the title of any other page never leaves your Mac.
- The version check: once a day and when you press "Check for updates" (a query to GitHub's public API, with nothing of yours in it). The daily one can be turned off in Settings > About.

There are no analytics, accounts or background connections. Events, reminders and notifications are read locally and sent nowhere. The note is kept in a file only you can read, and the mirror's camera records nothing.

## Troubleshooting

- **The lyrics do not appear when I lock.** Look at the log: `tail -f ~/Library/Logs/MycSs.log` (or Settings > About > Open the log). Check that the song is playing and that you granted Automation.
- **A song has no lyrics.** Some are not in any source; MycSs tries again and centres the cover. The benchmark (`MycSs --lyrics-bench`) measures how many well known songs it finds.
- **The browser does not appear.** Turn on "Allow JavaScript from Apple Events" in it (Chrome: View › Developer; Safari: the Develop menu). General › Player says what is missing in each one. Firefox and Zen do not need it.
- **A song has the cover of another.** General › Player › "Delete the saved ones"; they are searched for again.
- **Accessibility or Full Disk Access were lost after an update.** It is normal without notarization: grant them again in System Settings > Privacy & Security. For Full Disk Access, MycSs does not appear in the list by itself: add it with "+".
- **The notch does not show on a display.** Notch > "Displays" chooses only the Mac's or all of them.
- **It does not start, or it closes.** Look in `~/Library/Logs/DiagnosticReports` and open an issue with the log.

## If you want to see or change the code

- [`docs/README.md`](docs/README.md): index of the documentation (specs, decisions, brand), in Spanish.
- [`docs/architecture/internals.md`](docs/architecture/internals.md): how it works inside (reading the music, delay, notch, permissions, traps), in Spanish.
- [`CONTRIBUTING.md`](CONTRIBUTING.md): how to build, test and which rules to follow.
- [`CHANGELOG.md`](CHANGELOG.md) and [`docs/RELEASING.md`](docs/RELEASING.md): versions and how one is published.

```bash
./scripts/verify.sh           # builds, tests itself and checks the links of the documentation
./scripts/verify.sh --notch   # also opens the real notch and presses its controls
```

## Roadmap

- Notarization with a Developer ID (no warnings on opening, no permissions lost on updating).
- Lyrics, clock and cover as loose pieces on the desktop.
- GIFs of the app in this README.

## Licence and credits

[MIT](LICENSE) © 2026 Frenkiieeee.

- The notch is inspired by [boring.notch](https://github.com/TheBoredTeam/boring.notch) (GPL-3.0). **None of its code was copied**; only the product idea.
- Lyrics from [LRCLIB](https://lrclib.net) (CC0), NetEase Cloud Music and QQ Music (undocumented endpoints; if they stop answering, the app goes on with LRCLIB). Lyrics belong to their authors.
- Mascot and brand: Frenkiieeee (see [`docs/brand/frenkiieeee.md`](docs/brand/frenkiieeee.md)). Nunito typeface, OFL licence.
