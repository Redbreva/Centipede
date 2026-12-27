# Centipede — v1.8

A standalone native macOS arcade reimagining of the classic BBC Micro and arcade coin-op **Centipede**, built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — zero external dependencies. Features Retina Metal rendering, a crisp dark obsidian-slate tile floor, sculpted 3D toadstool mushrooms, an authentic BBC Micro 8-bit picture, particle effects, haptics, and full controller support.

Classic *Centipede* arcade gameplay, played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, in **Hi-Res** or as an 8-bit **BBC Micro** picture — defend the patrol zone at the bottom of the mushroom field against the winding centipede, diving fleas, scurrying spiders, and mushroom-poisoning scorpions. Every body segment shot splits the centipede and leaves a new mushroom behind. Version **1.4** puts the game in this BBC frame, widens the garden to fill the picture, and adds a new title page, a period BBC Micro title and a choice of keys, mouse or joystick on **F8**.
## Gallery

| Title page | Wave 1 — Moonlit Glade (Hi-Res) |
|---|---|
| ![Title page](docs/00_title.png) | ![Wave 1 — Moonlit Glade](docs/03_creatures.png) |
| **BBC Micro title page** | **Wave 1 on the BBC Micro** |
| ![BBC Micro title page](docs/01_title_micro.png) | ![Wave 1 on the BBC Micro](docs/03b_creatures_micro.png) |
| **Wave 6 — Copper Mire** | **Wave 6 on the BBC Micro** |
| ![Wave 6 — Copper Mire](docs/05_wave6.png) | ![Wave 6 on the BBC Micro](docs/11_micro.png) |
| **Scoring (F7)** | **Controls (F6)** |
| ![Scoring (F7)](docs/08_scoring.png) | ![Controls (F6)](docs/07_controls.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.8** | Click to start with the mouse (this code) | `Centipede-v1.8-macOS-arm64.dmg`, `Centipede-v1.8-macOS-arm64.zip` |
| **v1.7** | Clearer title page and a clean start | `Centipede-v1.7-macOS-arm64.dmg`, `Centipede-v1.7-macOS-arm64.zip` |
| **v1.6** | Remembered display | `Centipede-v1.6-macOS-arm64.dmg`, `Centipede-v1.6-macOS-arm64.zip` |
| **v1.5** | Controller pause and low-battery warning | `Centipede-v1.5-macOS-arm64.dmg`, `Centipede-v1.5-macOS-arm64.zip` |
| **v1.4** | The BBC frame and function-key strip | `Centipede-v1.4-macOS-arm64.dmg`, `Centipede-v1.4-macOS-arm64.zip` |
| **v1.3** | Warm synth and forest waltz theme | `Centipede-v1.3-macOS-arm64.dmg`, `Centipede-v1.3-macOS-arm64.zip` |
| **v1.2** | 3D mushrooms, 8-Bit & Arcade CRT modes | `Centipede-v1.2-macOS-arm64.dmg`, `Centipede-v1.2-macOS-arm64.zip` |
| **v1.1** | Earlier release | `Centipede-v1.1-macOS-arm64.dmg`, `Centipede-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Centipede-v1.0-macOS-arm64.dmg`, `Centipede-v1.0-macOS-arm64.zip` |

1. Download `Centipede-v1.8-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Centipede/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Centipede** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Centipede.app` in Terminal.

## What's New in v1.8

- **Click to start**: with MOUSE chosen on `F8`, a click on the picture now starts the game, and closes the High scores, Controls and Scoring pages. The title page says so. With KEYS or JOYSTICK, a click still does nothing.

## What Was New in v1.7

- **A clearer title page**: the lettering stands on dark panels, and in Hi-Res the garden behind it is darker and a little out of focus.
- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v1.6

- **The game remembers your display**: it now starts in the BBC Micro picture the first time (it always started in Hi-Res), then in whichever you last chose with `F12`.

The game is unchanged.

## What Was New in v1.5

- **Losing the controller pauses the game**, and the pause screen says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **A clearer pause screen**, showing which controls are chosen and that `F11` ends the game.
- **App icon** without its border ring.

## What Was New in v1.4

- **The BBC frame**: a fixed 4:3 picture (1024 × 768) over a strip of twelve red BBC function keys. The window is 1024 × 832 and keeps its shape when resized, with black bars round it. The side panels, the grid and the in-game menus have gone.
- **A wider garden**: the field is now landscape and fills the picture — 47 columns instead of 30, 72 starting mushrooms and a 19-segment first wyrm, with the same cell size and speed.
- **Score line**: SCORE, HIGH and WAVE along the top of the picture; spare lanterns along the bottom left, with the wave's palette name and the chain multiplier.
- **Function keys**: **F1** Play / Resume, **F2** Pause, **F3** Sound, **F4** Music, **F5** High scores, **F6** Controls, **F7** Scoring, **F8** Control, **F10** Full screen, **F11** Title, **F12** Hi-Res on/off. Keys that can't be used are dimmed; a key that is on is blue. Click them on the strip or press them on the keyboard.
- **F8 chooses the control: KEYS, MOUSE or JOYSTICK**. Keyboard only to start with; the choice is remembered. Change it on the title page or when paused. The mouse and a controller only play when chosen; in MOUSE, Lumen follows the pointer.
- **The pointer always stays visible**, and a click never starts a game: Space, Return or F1 do.
- **A new title page** (logo, PRESS SPACE OR F1 TO PLAY, the top three scores), **High scores**, **Controls** and **Scoring** pages on F5, F6 and F7, and a plain **PAUSED** screen.
- **A period BBC Micro title**: in the BBC Micro picture the title page has a blocky CENTIPEDE built from 8 × 8 character cells in MODE 2 colours, with its text in the BBC font.
- **Two pictures, not three**: the Arcade CRT mode has gone; F12 switches between Hi-Res and the BBC Micro picture.
- **Fixed**: page backgrounds are solid (rectangles no longer fade at their edges), and the streaks behind the title logo have gone.
- **Smaller screenshots** (1024 px wide) in this README and the user guide.

## Key Features

- **Cast & scoring**:

  | Creature | Points | Notes |
  |---|---|---|
  | **Wyrm head** | 150 | Each split promotes the next plate to a new head |
  | **Wyrm body** | 20 | Plants a spore pod where it falls |
  | **Spore pods** | 2 | Crumble lobe by lobe over four hits |
  | **Sporedrops** | 250 | Winged seeds that sow pods as they fall; the first hit makes them dive faster |
  | **Stiltmites** | 250 / 500 / 750 | Long-legged hunters of the patrol zone; worth more the closer they get |
  | **Blightmoths** | 800 | Sour the pods along their row. A wyrm touching a soured pod plunges straight down |

- **Chain multiplier**: wyrm hits landed in quick succession multiply their points, up to ×4.
- **Rules**: lose a lantern and the garden heals: damaged and soured pods regrow for 10 each. An extra lantern
  comes every 15,000.
- **Eight original wave palettes**: Moonlit Glade, Ember Hollow, Violet Fen, Frost Bracken, Rose Thicket,
  Copper Mire, Starfall Meadow and Blight Tide. They tint the pods, the wyrm, the creatures and the patrol-zone line.
- **The BBC frame**: a fixed 4:3 picture over a strip of twelve red BBC function keys, letterboxed when the window is resized or full screen, with the score line along the top and spare lanterns, the palette name and the chain multiplier along the bottom. The garden is 47 columns wide and fills the picture.
- **Two pictures** (`F12`; Metal, everything drawn in code):
  - **Hi-Res**: crisp beveled obsidian-slate tile floor (zero haze, fog, or grain), focused dynamic lantern highlights, and controlled ACES HDR bloom.
  - **BBC Micro**: razor-sharp un-filtered 8-bit pixel art and 8×8 bitmap typography on jet black, with a period block-letter title page in MODE 2 colours (`BBCTitle.swift`).
- **Title page & pages**: logo, PRESS SPACE OR F1 TO PLAY and the top three scores, with **High scores** (F5), **Controls** (F6) and **Scoring** (F7) pages.
- **Art**: Lumen, the wyrm's head, plates and walking legs, sculpted 3D toadstool mushrooms (cream stalks, gills, spotted caps, and poisoned variants across four damage stages), sporedrops, stiltmites and blightmoths — plus full 8-bit pixel-art equivalents for the BBC Micro picture.
- **Sound**: a real-time synthesiser with warm `.triangle`, `.sine`, filtered `.warmSaw`, and LFSR-noise voices with low-pass filtering and reverb. It plays an original 3/4 forest marimba waltz theme, softened octave-lower thorn shots and chimes, the wyrm's rising pulse, pod bursts, healing chimes, a stiltmite hum, a blightmoth warble, and distinct game-over cues.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Centipede/highscores.json`, shown on the title page (top three) and the F5 page.

## Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS**, **MOUSE** or **JOYSTICK**; the choice is remembered between runs, and the mouse and the controller only play when chosen. The keyboard always works.

| Action | Keyboard | Mouse / trackpad (F8 MOUSE) | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|---|
| Move (in the patrol zone) | Arrows or `W` `A` `S` `D` (`Shift` for fine moves) | Lumen follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | `Space`, `Z`, `J`, `Return` or `Ctrl` | Click and hold (or Force Click) | `✕`, `□`, `R2`, `R1` or `L2` | `A`, `X`, `RT`, `RB` or `LT` |
| Pause | `F2`, `Esc` or `P` | | Options | Menu |

Space, Return or F1 start a game. With MOUSE chosen, so does a click on the picture; with KEYS or JOYSTICK, a click never does.

The function keys (press them, or click them on the strip):

| Key | What | Key | What |
|---|---|---|---|
| `F1` | Play (Resume when paused) | `F7` | Scoring page (title page) |
| `F2` | Pause | `F8` | Control: KEYS / MOUSE / JOYSTICK (title page or paused) |
| `F3` | Sound on/off (also `M`) | `F9` | Not used |
| `F4` | Music on/off | `F10` | Full screen (also `F` or `⌃⌘F`) |
| `F5` | High scores page (title page) | `F11` | Back to the title page |
| `F6` | Controls page (title page) | `F12` | Hi-Res on/off (off is the BBC Micro picture; also `G`) |

Keys that can't be used are dimmed; a key that is on is blue.

## User Guide

The illustrated user guide, `Centipede_UserGuide.pdf`, is packed beside the app in the release downloads.

It is built from `docs/guide/Centipede_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Centipede` (`CENTIPEDE_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```zsh
./bundle_app.sh
open ~/Developer/Builds/Centipede/Centipede.app
```

Run the tests (pod erosion, splitting, chain multiplier, blight plunges, sporedrops, stiltmite scoring,
blightmoths, death and healing, extra lanterns, wave clears, high scores):

```zsh
./run_tests.sh
```

Render the screenshot set without opening a window:

```zsh
~/Developer/Builds/Centipede/.build/release/CentipedeApp --snapshot ~/Developer/Builds/Centipede/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Centipede/dist/`):

```zsh
./package_release.sh 1.8
```

### In a browser

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the
Mac downloads, and the Mac app doesn't need it.

## Project Structure

| Path | What |
|---|---|
| `Web/` | The browser version: its own shaders and settings; the rest is shared, in BBCGameKit |
| `Sources/CentipedeCore/GameEngine.swift` | Grid, wyrm movement and splitting, creatures, scoring, waves, healing |
| `Sources/CentipedeCore/GardenPalettes.swift` | The eight wave palettes |
| `Sources/CentipedeApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and the forest-floor shader |
| `Sources/CentipedeApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | Procedural sprite art, glyphs, app icon |
| `Sources/CentipedeApp/BBCFrame.swift`, `BBCTitle.swift` | The 4:3 picture and function-key strip; the BBC Micro block title |
| `Sources/CentipedeApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Title page, pages, score line, HUD, particles |
| `Sources/CentipedeApp/Audio.swift` | Chip synthesiser and music |
| `Sources/CentipedeApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

## History

v1.0 of this repository was the initial edition. v1.1 reworked the night-garden art, Metal forest-floor lighting,
palettes, scoring, sound and music. v1.2 replaces the dithered 8-bit mode with crisp coin-op pixel art and an 8×8 bitmap font, makes Arcade CRT scanlined 8-bit, adds sculpted 3D toadstool mushrooms and a clean obsidian-slate tile floor to Modern HD, and updates the Hi-Res app icon. v1.3 introduces a warm non-square-wave synth with an original 3/4 forest marimba waltz title theme, octave-lower softened SFX, and responsive sidebars that scale cleanly on narrower windows. v1.4 puts the game in the BBC frame: a fixed 4:3 picture over a strip of twelve red BBC function keys, with a landscape garden 47 columns wide, a new title page with a period BBC Micro block title, F5/F6/F7 pages, and a choice of keys, mouse or joystick on F8; the Arcade CRT mode is gone, so F12 switches between Hi-Res and the BBC Micro picture.
