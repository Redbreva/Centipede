---
title: Centipede
subtitle: Classic BBC Micro & Arcade remake for macOS, version 1.4
cover: ../01_title_micro.png
cover_alt: The BBC Micro title page
palette: 2E5016 5B8C2A EAF3DE
---
A standalone native macOS arcade remake of the classic BBC Micro and arcade coin-op **Centipede**, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

Defend the lower patrol zone against a winding centipede descending through a field of mushrooms alongside fleas, spiders, and mushroom-poisoning scorpions. Every hit splits the centipede and drops a new mushroom where the segment fell. The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, in **Hi-Res**, with sculpted 3D mushrooms on a crisp dark obsidian-slate tile floor, or as a crisp 8-bit **BBC Micro** picture.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![BBC Micro title page](../01_title_micro.png) |
|---|---|
| ![Wave 1 — Moonlit Glade (Hi-Res)](../03_creatures.png) | ![Wave 1 on the BBC Micro](../03b_creatures_micro.png) |
| ![Wave 6 — Copper Mire (Hi-Res)](../05_wave6.png) | ![Wave 6 on the BBC Micro](../11_micro.png) |

# The screen

The game fills a fixed 4:3 picture (1024 × 768) with a strip of twelve red BBC function keys under it. The window is 1024 × 832 and keeps its shape when you resize it or go full screen, with black bars round it.

- **The garden** fills the picture: 47 columns wide, with 72 mushrooms at the start and a 19-segment wyrm in the first wave. Lumen moves in the patrol zone below the dashed line.
- **The score line** runs along the top of the picture: **SCORE**, **HIGH** and **WAVE**.
- **Along the bottom** are your spare lanterns (bottom left), the wave's colour palette (Moonlit Glade, Copper Mire and so on) and, while it lasts, the **CHAIN** multiplier.
- **The function-key strip** shows what each key does now. Press the key on the keyboard or click it on the strip. A key that can't be used is dimmed; a key that is on (the page you are looking at, PLAYING, PAUSE, HI-RES) is blue.
- **The mouse pointer** always stays visible, and a click never starts a game.

# The title page

The title page shows the CENTIPEDE logo over the garden, **PRESS SPACE OR F1 TO PLAY** and the top three scores. Press **Space**, **Return** or **F1** to play. **F5** shows the whole high-score table, **F6** the controls and **F7** what each creature is worth; press the key again or **Esc** to close the page.

In the BBC Micro picture the title is a period one: a blocky CENTIPEDE built from 8 × 8 character cells in MODE 2 colours, with the page's text in the BBC font.

![The Scoring page (F7)](../08_scoring.png)

# Pausing

**F2**, **Esc** or **P** pauses the game and shows a plain **PAUSED** screen. **F2**, **Esc** or **F1** (RESUME) carries on; **F11** goes back to the title page. You can change the control with **F8** while paused.

# Features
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
- **Rules**: lose a lantern and the garden heals: damaged and soured pods regrow for 10 each. An extra lantern comes every 15,000.
- **Eight original wave palettes**: Moonlit Glade, Ember Hollow, Violet Fen, Frost Bracken, Rose Thicket, Copper Mire, Starfall Meadow and Blight Tide. They tint the pods, the wyrm, the creatures and the patrol-zone line.
- **Two pictures** (F12; Metal, everything drawn in code):
  - **Hi-Res**: crisp beveled obsidian-slate tile floor (no haze or grain), focused dynamic lantern highlights, and ACES HDR bloom.
  - **BBC Micro**: un-filtered 8-bit pixel art and an 8×8 bitmap font on pure jet black, with a period block-letter title page in MODE 2 colours.
- **Art**: Sculpted 3D toadstool mushrooms (cream stalks, gills, spotted caps, four damage stages) and creatures in Hi-Res, paired with authentic 8-bit pixel sprites in the BBC Micro picture.
- **Sound**: a real-time synthesiser with warm `.triangle`, `.sine`, filtered `.warmSaw`, and LFSR-noise voices with low-pass filtering and reverb. It plays an original 3/4 forest marimba waltz theme, softened octave-lower thorn shots and chimes, the wyrm's rising pulse, pod bursts, healing chimes, a stiltmite hum, a blightmoth warble, and distinct game-over cues.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Centipede/highscores.json`, shown on the title page (top three) and the F5 page.

# Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS**, **MOUSE** or **JOYSTICK**; the choice is remembered between runs, and the mouse and the controller only play when chosen. The keyboard always works.

| Action | Keyboard | Mouse / trackpad (F8 MOUSE) | DualSense / Xbox (F8 JOYSTICK) |
|---|---|---|---|
| Move (in the patrol zone) | Arrows or W A S D (Shift for fine moves) | Lumen follows the pointer | Left stick or D-pad |
| Fire (hold to repeat) | Space, Z, J, Return or Ctrl | Click and hold (or Force Click) | ✕, □, R2, R1 or L2 / A, X, RT, RB or LT |
| Pause | F2, Esc or P |  | Options / Menu |

Space, Return or F1 start a game; a click never does.

![The Controls page (F6)](../07_controls.png)

# Function keys

Press a function key on the keyboard, or click it on the strip. Keys that can't be used are dimmed; a key that is on is blue.

| Key | What | Key | What |
|---|---|---|---|
| F1 | Play (Resume when paused) | F7 | Scoring page (title page) |
| F2 | Pause | F8 | Control: KEYS / MOUSE / JOYSTICK (title page or paused) |
| F3 | Sound on/off (also M) | F9 | Not used |
| F4 | Music on/off | F10 | Full screen (also F or ⌃⌘F) |
| F5 | High scores page (title page) | F11 | Back to the title page |
| F6 | Controls page (title page) | F12 | Hi-Res on/off (off is the BBC Micro picture; also G) |

# Installing a release
1. Download Centipede-v1.4-macOS-arm64.dmg (or the .zip) from the [Releases](https://github.com/Redbreva/Centipede/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Centipede** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/Centipede.app` in Terminal.

# Building and running

Everything builds outside iCloud Drive, in `~/Developer/Builds/Centipede` (`CENTIPEDE_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```
./bundle_app.sh
open ~/Developer/Builds/Centipede/Centipede.app
```

Run the tests (pod erosion, splitting, chain multiplier, blight plunges, sporedrops, stiltmite scoring, blightmoths, death and healing, extra lanterns, wave clears, high scores):

```
./run_tests.sh
```

Render the screenshot set without opening a window:

```
~/Developer/Builds/Centipede/.build/release/CentipedeApp --snapshot ~/Developer/Builds/Centipede/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Centipede/dist/`):

```
./package_release.sh 1.4
```

# Layout

| Path | What |
|---|---|
| `Sources/CentipedeCore/GameEngine.swift` | Grid, wyrm movement and splitting, creatures, scoring, waves, healing |
| `Sources/CentipedeCore/GardenPalettes.swift` | The eight wave palettes |
| `Sources/CentipedeApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and the forest-floor shader |
| `Sources/CentipedeApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | Procedural sprite art, glyphs, app icon |
| `Sources/CentipedeApp/BBCFrame.swift`, `BBCTitle.swift` | The 4:3 picture and function-key strip; the BBC Micro block title |
| `Sources/CentipedeApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Title page, pages, score line, HUD, particles |
| `Sources/CentipedeApp/Audio.swift` | Chip synthesiser and music |
| `Sources/CentipedeApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

# History

v1.0 of this repository was the initial edition. v1.1 reworked the night-garden art, Metal forest-floor lighting, palettes, scoring, sound and music. v1.2 brings authentic razor-sharp 8-Bit pixel art and an 8×8 arcade bitmap font, scanlined Arcade CRT (matching the 8-bit visuals), sculpted 3D toadstool mushrooms and a crisp obsidian-slate tile floor in Modern HD, and an updated Hi-Res app icon. v1.3 introduces a warm non-square-wave synth with an original 3/4 forest marimba waltz title theme, octave-lower softened SFX, and responsive sidebars that scale cleanly on narrower windows. v1.4 puts the game in the BBC frame: a fixed 4:3 picture over a strip of twelve red BBC function keys, with a landscape garden 47 columns wide, a new title page with a period BBC Micro block title, F5/F6/F7 pages, and a choice of keys, mouse or joystick on F8; the Arcade CRT mode is gone, so F12 switches between Hi-Res and the BBC Micro picture.
