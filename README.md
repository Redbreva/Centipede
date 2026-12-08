# Centipede — v1.3

A standalone native macOS arcade reimagining of the classic BBC Micro and arcade coin-op **Centipede**, built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — zero external dependencies. Features Retina Metal rendering, a crisp 24×24 dark obsidian-slate tile grid, sculpted 3D toadstool mushrooms, authentic 8-bit arcade pixel art and CRT modes, particle effects, haptics, and full controller support.

Classic *Centipede* arcade gameplay presented in three display modes — defend the player zone at the bottom of the mushroom field against the winding centipede, diving fleas, scurrying spiders, and mushroom-poisoning scorpions. Every body segment shot splits the centipede and leaves a new mushroom behind.

## Gallery

| Title screen | Modern HD (3D Mushrooms) |
|---|---|
| ![Title screen](docs/00_title.png) | ![Modern HD gameplay](docs/03_creatures.png) |

| Arcade CRT (Scanlines) | 8-Bit Arcade |
|---|---|
| ![Arcade CRT](docs/03b_arcade_crt.png) | ![8-Bit Arcade](docs/03c_8bit.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.3** | Current version (this code) | `Centipede-v1.3-macOS-arm64.dmg`, `Centipede-v1.3-macOS-arm64.zip` |
| **v1.2** | Previous release | `Centipede-v1.2-macOS-arm64.dmg`, `Centipede-v1.2-macOS-arm64.zip` |
| **v1.1** | Earlier release | `Centipede-v1.1-macOS-arm64.dmg`, `Centipede-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Centipede-v1.0-macOS-arm64.dmg`, `Centipede-v1.0-macOS-arm64.zip` |

1. Download `Centipede-v1.3-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Centipede/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Centipede** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Centipede.app` in Terminal.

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
  Copper Mire, Starfall Meadow and Blight Tide. They tint the pods, the wyrm, the creatures and the arena rails.
- **Renderer** (Metal, everything drawn in code):
  - **Modern HD**: crisp beveled 24×24 obsidian-slate tile floor (zero haze, fog, or grain), focused dynamic lantern highlights, and controlled ACES HDR bloom.
  - **Arcade CRT**: authentic 8-bit arcade pixel-art graphics overlaid with CRT scanlines, subtle RGB triad phosphor mask, phosphor bloom, and barrel curvature.
  - **8-Bit** (`G` to cycle): razor-sharp un-filtered 1980s coin-op pixel art and 8×8 bitmap typography on jet black.
- **Art**: Lumen, the wyrm's head, plates and walking legs, sculpted 3D toadstool mushrooms (cream stalks, gills, spotted caps, and poisoned variants across four damage stages), sporedrops, stiltmites and blightmoths — plus full 8-bit pixel-art equivalents for Arcade CRT and 8-Bit modes.
- **Sound**: a real-time synthesiser with warm `.triangle`, `.sine`, filtered `.warmSaw`, and LFSR-noise voices with low-pass filtering and reverb. It plays an original 3/4 forest marimba waltz theme, softened octave-lower thorn shots and chimes, the wyrm's rising pulse, pod bursts, healing chimes, a stiltmite hum, a blightmoth warble, and distinct game-over cues.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Centipede/highscores.json`.

## Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Move (in the patrol zone) | Arrows or `W` `A` `S` `D` (`Shift` for fine moves) | Lumen follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | `Space`, `Z`, `J` or `Return` | Click and hold (or Force Click) | `✕`, `□`, `R2`, `R1` or `L2` | `A`, `X`, `RT`, `RB` or `LT` |
| Pause | `Esc` or `P` | | Options | Menu |

Also: `M` mute, `G` display mode, `F` (or `⌃⌘F`) full screen.

## User Guide

The illustrated user guide, `Centipede_UserGuide.pdf`, is packed beside the app in the release downloads (from the next release on).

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
./package_release.sh 1.3
```

## Project Structure

| Path | What |
|---|---|
| `Sources/CentipedeCore/GameEngine.swift` | Grid, wyrm movement and splitting, creatures, scoring, waves, healing |
| `Sources/CentipedeCore/GardenPalettes.swift` | The eight wave palettes |
| `Sources/CentipedeApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and the forest-floor shader |
| `Sources/CentipedeApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | Procedural sprite art, glyphs, app icon |
| `Sources/CentipedeApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, side panels, HUD, particles |
| `Sources/CentipedeApp/Audio.swift` | Chip synthesiser and music |
| `Sources/CentipedeApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

## History

v1.0 of this repository was the initial edition. v1.1 reworked the night-garden art, Metal forest-floor lighting,
palettes, scoring, sound and music. v1.2 replaces the dithered 8-bit mode with crisp coin-op pixel art and an 8×8 bitmap font, makes Arcade CRT scanlined 8-bit, adds sculpted 3D toadstool mushrooms and a clean obsidian-slate tile floor to Modern HD, and updates the Hi-Res app icon. v1.3 introduces a warm non-square-wave synth with an original 3/4 forest marimba waltz title theme, octave-lower softened SFX, and responsive sidebars that scale cleanly on narrower windows.
