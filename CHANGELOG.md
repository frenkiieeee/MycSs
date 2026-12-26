# Changelog

All notable changes to MycSs are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.4.0] - 2026-12-26

### Changed
- **MycSs uses much less of the Mac.** Spotify and Music now tell it when something changes,
  instead of being asked several times a second, and nothing runs while every display is
  off. With music and the closed notch it wakes the processor about 4 times a second (it
  was 16) and uses a third of what it did; the full screen lyrics need between a
  third and a half less energy and, with the default background, less than half the memory.
- The display is no longer held awake without limit on the lock screen: the new default,
  "Encendida mientras suene música", lets it sleep two minutes after the music stops. If you
  had chosen a mode, it stays as you left it (General, Pantalla de bloqueo).
- Videos in the browser that do not look like a song (tutorials, trailers, podcasts) are no
  longer searched for lyrics, so their titles are not sent to the lyrics services.
- With the Low Power Mode of macOS on, the animations run slower and without glows or
  moving blurs.
- With an app in full screen the notch now **hides at rest** on that display and opens when you
  point at it; alerts and the volume still show for a moment. Notch, System, "In full screen"
  brings back the old way (always visible) or hides it completely.
- The window that creates events and reminders (press the date in the calendar widget) is
  new: type "Lunch with Marta tomorrow 14:00" and the day and time fill in; its own month
  with dots on busy days, calendar, all day, start and end, location, repeat, alert, link
  and notes, a warning when it overlaps another event, and list and priority for reminders.
  It now closes only with Esc, Cancel or a click outside.
- With Accessibility granted, new apps now show their notifications **only in the notch**
  (macOS's own banner is closed, which also takes it out of Notification Centre). Apps you
  already set keep their rule; change it in Notch, Avisos, "Dónde se ven".

### Added
- **MycSs in English.** The whole app (menus, settings, notch, alerts and permission texts)
  is now in Spanish and English. It follows the language of the Mac, or the one you pick in
  General, "Language", and changes at once. The days and months follow it too, and the event
  panel understands dates in both ("3 de enero", "January 3rd").
- **Gestures on the notch**: two fingers to the sides over the cover (or over the closed notch)
  change the song, and up and down move the volume or the brightness. Each one can be
  changed or turned off in Notch, Music.
- **A launcher in the notch**: a new tab with up to 16 shortcuts of yours: apps, files,
  folders, links, your macOS Shortcuts, and four of its own (screenshot, dark mode, lock and
  keep the Mac awake). Choose and order them in Notch, Launcher, or hide the tab.
- **Focus**: a new widget with cycles of work and rest (25 and 5 minutes, or yours), the round
  and how many you did today. While you work the alerts of other apps wait and come together
  at the break, and it can run a Shortcut of yours when work starts and stops.
- **Note** and **Mirror**, two more widgets: a note that saves itself, in a file only you can
  read, and the camera, to see yourself before a call. The camera turns on only when you press
  it and off when the notch closes; nothing is recorded. The three are off until you turn them
  on in Notch, Widgets.
- Apps that hide the notch while they are in front, for games and presentations (Notch,
  System).
- "Con batería, dejar que se apague" (General, Pantalla de bloqueo): on battery the display
  sleeps as usual, whatever the mode.
- "Buscar la letra otra vez" in the menu ("Ajustar esta letra"): forgets what was kept of
  the song and asks every service again, also for a video that was not taken for a song.
- MycSs checks once a day for a new version and says so in the notch and the menu; press it to
  get the download. It never installs by itself, and it can be turned off in About.
- Press an event in the calendar widget to change or delete it.
- More layers for the notch (Notch, Aspecto): your own accent and background colours,
  gradients, borders, a glow while music plays, textures and shadow; what goes on each side
  of the closed notch and the size of its text; three new ways of opening (drop, unfold and
  zoom); and three new styles: Neón, Retro and Aurora.
- Screens without a notch (the island) can have their own look, content and movement, part
  by part; until then they follow the notch.
- New things the cover can be: a vinyl record with its arm, a CD and a cassette whose tape
  passes from one reel to the other with the song.
- A choice of how the cover comes in when the music starts (grow, drop and roll, flash,
  wave or none), and four new visualizers: mirrored, filled wave, beat and particles.
- More of what the Mac does, each with its own switch and no new permission: the sound
  moving to another output, low battery (20 and 10 %), headphones running low, mice,
  keyboards and trackpads, external disks and screens, losing and recovering the internet,
  and the microphone being in use (off by default).
- With more than one player open (say YouTube in the browser and Spotify), pressing the
  cover, in the open or the closed notch, moves the controls to the next one: the cover
  turns, the player is named for a moment and dots under it show how many there are.
  Nothing is paused.
- Move the lyrics earlier or later (up to 2 s): for every song in the lyrics settings
  ("Sincronía"), or for the one playing from the menu ("Ajustar esta letra").
- Shuffle and repeat in the open notch's player (Spotify and Apple Music): two small
  buttons beside the transport, lit when on; Apple Music also has "repeat one".
- The notch tells what the Mac does: plugging or unplugging the charger ("Cargando", the
  time left and the percent; "Sin cargador"; "Batería cargada"), and Bluetooth speakers and
  headphones connecting or disconnecting. AirPods are recognised: their model's symbol and
  the battery of each earbud and the case. It needs no permission (it listens to the audio
  devices, not to Bluetooth) and can be turned off in Notch, Avisos, "Avisos del Mac".
- Macs and screens without a notch (a notch-less MacBook, an external monitor): the
  notch is now a **mini Dynamic Island**: a small round pill inside the menu bar, always
  visible, that widens with music and drops down into a full island for a title, a
  notification or the timer (or it can hang from the top edge like a notch, or float under
  the bar). Notch, Aspecto, "Pantallas sin notch": the shape, whether it shows at rest or
  stays invisible, and the width of its zone. It opens
  from the top centre edge of the screen, or from the new "Abrir el notch" item of the
  menu. The settings preview can show "Con notch" or "Sin notch" to try it on any Mac.
  The old fixed 170x28 pill, taller than the menu bar, is gone.
- Notch surfaces: besides the plain black, the notch can be **glass** (it blurs what is
  behind it, with a sheen and a rim of light) or **tinted glass** (the accent colour
  poured into it), with its own transparency and roundness of the corners (Notch,
  Aspecto). The idle notch stays black so it still joins the cut-out. Two new notch
  styles, "Cristal" and "Isla" (amber tinted glass, large corners, ring volume), and
  three new accents (amber, sky, rose). All of it is saved in your own styles, so a
  combination can be kept as a template.
- A ruler for the timer, like the iPhone's island: drag it sideways to pick the minutes
  and press "Iniciar" (Notch, Aspecto, Temporizador; "Isla" uses it).
- Homebrew from this very repository, always up to date: `brew tap frenkiieeee/mycss
  https://github.com/frenkiieeee/MycSs`, then `brew install --cask mycss` for the
  numbered releases or `mycss@nightly` for what is on `main` (rebuilt on every push,
  `brew upgrade --cask --greedy-latest mycss@nightly`). The release workflow points
  the stable cask at each new release by itself.
- `scripts/changelog.py` (check, release, notes): the release turns `[Unreleased]` into
  the new version with its date and links, and its notes become the GitHub release.
- The notifications the notch showed are kept between runs (the last 50, in a file only
  the user can read, off with "Recordar el historial al reiniciar"). Opening one takes it
  out of "Avisos"; the widget header counts what is left.
- The clipboard widget keeps pictures (a screenshot copied with Ctrl, an image copied
  from a page or the Finder), shown big over the list when the pointer is on one, and a
  button to clear it (the widget is titled "Copiado" now so it fits).
- The browser as a player: what plays in a tab of Chrome, Safari, Brave, Edge, Arc,
  Vivaldi, Firefox, Zen, Floorp, LibreWolf or Waterfox shows and can be controlled like
  Spotify, with the tab's icon as the cover. "Automático" includes it (General, Player,
  can be turned off; choosing "Navegador" always reads it); Chrome and
  the like need "Allow JavaScript from Apple Events", Firefox and Zen need nothing (they
  are read from the system's Now Playing, with a small library of ours that `perl`
  loads, and the favicon comes from the browser's saved session). A click on the player's icon on the cover (or "Reproductor" in the menu)
  moves to the next player that has something.
- Notifications per app: in the notch and the system, the notch only (the system's
  banner is closed with Accessibility, experimental) or the system only, with a rule
  for new apps. Several in a row from one app are counted, the text can be hidden,
  and a new "Notificaciones" widget keeps the last ones. Their own settings tab, "Avisos".
- Notch timing: open on hover or on click, and how long it waits to open and to close.
  Dragging files: on or off, how long to hold them over the notch, and how wide the zone is.
- A button to clear the saved covers (General, Player).
- A shortcut of its own for the keyboard light: Option+F2 raises it and Option+F1
  lowers it (it works with the brightness keys or with plain F keys). Each shortcut
  can be recorded again, cleared or restored. The change shows in the notch, and on
  the lock screen, with the volume and brightness indicator (same style, numbers and
  motion) and its own icon, a keyboard with rays of light. It needs Accessibility and
  a Mac with a keyboard light; Notch settings, tab "Teclas".
- The volume and brightness indicator also shows on the lock screen (top right),
  where the notch is hidden, in the same style, numbers and motion as the notch. It
  can be turned off and has six animations (fade, slide, grow, pop, drop, blur).

### Changed
- The notch settings show what each option does: movement, how it opens, new song,
  surface, timer, accent, cover, visualiser, the shape and rest of the island, and the
  volume indicator are now rows of cards, each with a small picture of itself and the one in
  use lit, instead of menus.
- The island on screens without a notch moves like the notch does, and better: its corners
  follow the spring with the size (a capsule that rounds as it grows), the shadow comes and
  goes with it instead of appearing at once, a notification or the timer comes out with a
  little rebound (set by the movement style), and the island swells under the pointer and
  squeezes when pressed. The notch with a physical cut-out is unchanged.
- The notch always opens at the start: the home page and its first widget, not the page
  or widget it was left on (dragging files still opens the shelf).
- «Avisos» keeps only what is pending. A notification leaves the list when it was
  dismissed or clicked in the Notification Centre or withdrawn by its app once the message
  was read, when its app comes to the front, when it has been there for 24 hours, or with
  the new cross each row shows under the pointer (it takes it out without opening the app).
  The «Avisos» icon in the widget row carries the number waiting.
- The timer drops under the closed notch, like a notification, instead of squeezing the
  time into its side: it fits at any size of the notch, and the sides keep the music.
- The names and icons of the apps in notifications are looked up once, not on every redraw.
- Notifications reach the notch as soon as macOS stores them (about 50 ms; before, up
  to a second): the database is watched instead of read every second.
- With the notch open, a new song animates: the cover fades in over the old one
  with a small beat, and the title and artist are replaced with the song change
  animation (also for songs skipped in a row).

### Fixed
- `install.sh` stopped without a word when GitHub had no numbered release; it now says so and
  that nothing was changed.
- "Mostrar letras al bloquear la Mac" did nothing: turned off, the lyrics showed anyway.
- The lyrics that were found are kept between launches, as intended. The folder for them was
  never created, so every launch asked for every song again. Songs without lyrics are also
  remembered, for a week.
- The notch and the lyrics are put back in their place when the Mac wakes up and when a
  display is connected, removed or changed.
- With two displays of different sizes, the line being sung could sit off its place on one
  of them.
- A service that refused to answer was taken for a song without lyrics.
- The turning record was choppy (20 frames a second). It now turns at the screen's own
  rate, speeds up and coasts to a stop, and with music the closed notch uses a fraction of
  the processor it did.
- Several notifications at once no longer replace each other: they wait their turn (with
  "+N"), those of one app are counted and summed up from four, what the Mac says goes
  first, and pointing at one stops the line.
- A burst of more than 20 notifications is read whole, without stopping the animations.
- Closing the system's banner no longer matches on a two-letter fragment, and keeps trying
  for each one of a pile.
- Lyrics ran late, about 0.4 s behind the voice on screen and 1 s with only the notch
  (both Spotify and Apple Music).
- Apple Music songs streamed outside the library are detected on macOS 26 and later,
  where Music stops telling AppleScript what the current track is.
- Lyrics of another artist or another recording (live, remix, much longer or shorter)
  are no longer shown; a song may now have none rather than a wrong one.
- Two songs in a row with the same title are told apart.
- Apple Music's cover is asked again when it arrives late, and the previous song's is
  never used.
- The new-song banner of the notch and the island could narrow back with no animation, so it looked like it closed at once. The peek now comes and goes with its own explicit animation, and a test changes the song while the island is closed, open and closing.
- The island, and the notch too, slid to the side while opening (the shape stayed
  anchored to the left and grew to the right) and sometimes closed without animating; with
  two screens, pointing at one island made both swell. A `scaleEffect` over a size that is
  animating was the cause. The self test now measures the drawn shape on every frame of the
  opening.
- Much lower CPU and battery use with the Mac unlocked: the app used about 50 % of a
  core doing nothing, and now about 1 % paused and 7 to 9 % while music plays (the notch's
  own animation). Three causes: the hidden lock screen panels kept drawing the lyrics,
  clock and background on every tick of the visual clock (they now hold an empty view
  until the lock screen is up), the lock screen follower asked the window server for every
  window twice per tick even when unlocked (and presented the hidden panels again), and the
  player was read five times a second for nobody.
- The "Minimal" style left the cover stuck to the top while the lyrics were in the
  middle; without the clock the cover is now centred with them.
- The open notch no longer shifts when the notifications widget is shown: it is one row
  shorter, titled "Avisos", and its "Borrar" button is in the header.
- With Spotify's DJ, a song could keep the previous singer's cover for good: a cover
  found in the cache left no URL to compare with, so Spotify's late URL was taken as the
  new song's and saved. Every player URL is now remembered with its song, the title is
  read together with the artist, and the old cache is dropped once. The DJ's own
  segments ("Up next", a `spotify:media:` item) are no longer searched for lyrics or
  covers, and each one has its own cover key.
- The log no longer grows without bound: one repeated lock screen line is written once
  every 500 times, and past 5 MB the file moves to `MycSs.log.1`.
- The shelf opened by itself with any click and hold near the notch after a first drag
  of files (the system keeps the last dragged files); now only a real drag counts.

## [0.2.5] - 2026-11-16

First packaged release: installable from a disk image, a script or Homebrew.

### Added
- Lyrics on the lock screen and as a full screen mode (global shortcut, menu, idle),
  word by word, for Spotify and Apple Music. Sources: LRCLIB, NetEase, QQ Music.
- Theme from the album cover, animated backgrounds, clock with auto hide, and a
  small `@frenkiieeee` signature that fades with inactivity.
- Animated song change (fade, slide or cinematic) that covers songs with and
  without lyrics.
- Player controls under the cover, Esc or a click outside to leave, and the cover
  centred when a song has no lyrics.
- The notch: music with cover and visualiser, peek on song change (to the sides
  or down, with size and duration), volume and brightness indicator (bar, slider,
  ring, segments), notifications, shelf, and widgets (calendar, reminders, timer,
  system, clipboard). It can also show on other screens.
- Create events and reminders by pressing the date of the calendar widget.
- Styles for the lyrics and the notch, with your own styles (create, edit, delete),
  live previews and viewing a style without applying it.
- Settings window with sidebar, live previews and a quit button.
- Semantic versioning (`VERSION`, `MycSs --version`), disk image builder
  (`scripts/make-dmg.sh`), `install.sh`, `scripts/uninstall.sh`, a Homebrew cask,
  CI and release workflows.
- Open at login (System login items) and a manual check for updates in About.

### Changed
- Minimum macOS is 15 in the app bundle too (it said 14 by mistake).

### Fixed
- Hiding the menu bar icon no longer ends the app (stack overflow in the status
  item observer).
- Settings controls redraw when clicked and the running notch follows the settings.

[Unreleased]: https://github.com/frenkiieeee/MycSs/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/frenkiieeee/MycSs/compare/v0.2.5...v0.4.0
[0.2.5]: https://github.com/frenkiieeee/MycSs/releases/tag/v0.2.5
