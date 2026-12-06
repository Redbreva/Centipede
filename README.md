# Centipede — v1.1

An original night-garden shooter for macOS, in the spirit of the 8-bit home-micro and arcade shooters of the
early 1980s but built to current standards: Retina Metal rendering with HDR bloom, a procedural forest-floor
backdrop with moving lantern light, particle effects, haptics and full controller support.

You are **Lumen**, a lantern-beetle sentinel. An armoured larva chain crawls down through a
field of glowing spore pods towards your patrol zone. Every hit on a body plate splits the chain, and every split
plants a new pod where the plate fell.

## Gallery

| Title screen | Wave 6 gameplay |
|---|---|
| ![Title screen](docs/00_title.png) | ![Wave 6 gameplay](docs/05_wave6.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.1** | Current version (this code) | `Centipede-v1.1-macOS-arm64.dmg`, `Centipede-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Centipede-v1.0-macOS-arm64.dmg`, `Centipede-v1.0-macOS-arm64.zip` |

1. Download `Centipede-v1.1-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Centipede/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Centipede** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Centipede.app` in Terminal.

## Key Features

- **Original cast**:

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
  - A procedural forest floor: loam, leaf litter, moss, pebbles, dappled moonlight and drifting spores.
  - Lumen's lantern, thorns, wyrm eyes and every burst light the ground around them.
  - HDR bloom with ACES tone mapping.
  - Three display modes (`G`): **Modern HD**, **Arcade CRT** and **8-Colour Micro**.
- **Art**: Lumen, the wyrm's head, plates and walking legs, four pod damage states (healthy and blighted),
  sporedrops, stiltmites and blightmoths are original top-down designs drawn with Core Graphics. Each has a
  glow mask, and each wave's palette tints them.
- **Sound**: a real-time chip synthesiser (square waves and LFSR noise) with filtering and reverb. It plays
  thorn shots, the wyrm's rising crawl, pod bursts, healing chimes, a stiltmite hum, a blightmoth warble, an
  original title theme and jingles.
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
./package_release.sh 1.1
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

v1.0 of this repository was the initial edition. v1.1 reworks the night-garden art, Metal forest-floor lighting,
palettes, scoring, sound and music while keeping the grid engine.
