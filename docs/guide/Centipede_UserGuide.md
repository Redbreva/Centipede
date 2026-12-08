---
title: Centipede
subtitle: Classic BBC Micro & Arcade remake for macOS, version 1.3
cover: ../03c_8bit.png
cover_alt: Classic 8-Bit Arcade mode
palette: 2E5016 5B8C2A EAF3DE
---
A standalone native macOS arcade remake of the classic BBC Micro and arcade coin-op **Centipede**, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

Defend the lower patrol zone against a winding centipede descending through a field of mushrooms alongside fleas, spiders, and mushroom-poisoning scorpions. Every hit splits the centipede and drops a new mushroom where the segment fell. Play in crisp **8-Bit** arcade mode, switch to **Arcade CRT** with authentic scanlines, or play **Modern HD** with sculpted 3D mushrooms on a crisp dark obsidian-slate tile grid.

# Gallery

| ![Title screen](../00_title.png) | ![Modern HD (3D Mushrooms)](../03_creatures.png) |
|---|---|

| ![Arcade CRT (Scanlines)](../03b_arcade_crt.png) | ![Wave 6 Gameplay](../05_wave6.png) |
|---|---|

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
- **Eight original wave palettes**: Moonlit Glade, Ember Hollow, Violet Fen, Frost Bracken, Rose Thicket, Copper Mire, Starfall Meadow and Blight Tide. They tint the pods, the wyrm, the creatures and the arena rails.
- **Renderer** (Metal, everything drawn in code):
  - **Modern HD**: crisp beveled 24×24 obsidian-slate tile floor (no haze or grain), focused dynamic lantern highlights, and ACES HDR bloom.
  - **Arcade CRT**: razor-sharp 8-bit pixel art overlaid with CRT scanlines, phosphor mask, bloom, and subtle curvature.
  - **8-Bit** (G to switch): un-filtered classic arcade pixel art and 8×8 bitmap font on pure jet black.
- **Art**: Sculpted 3D toadstool mushrooms (cream stalks, gills, spotted caps, four damage stages) and creatures in Modern HD, paired with authentic 8-bit coin-op pixel sprites in Arcade CRT and 8-Bit modes.
- **Sound**: a real-time synthesiser with warm `.triangle`, `.sine`, filtered `.warmSaw`, and LFSR-noise voices with low-pass filtering and reverb. It plays an original 3/4 forest marimba waltz theme, softened octave-lower thorn shots and chimes, the wyrm's rising pulse, pod bursts, healing chimes, a stiltmite hum, a blightmoth warble, and distinct game-over cues.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Centipede/highscores.json`.

# Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Move (in the patrol zone) | Arrows or W A S D (Shift for fine moves) | Lumen follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire (hold to repeat) | Space, Z, J or Return | Click and hold (or Force Click) | ✕, □, R2, R1 or L2 | A, X, RT, RB or LT |
| Pause | Esc or P |  | Options | Menu |

Also: M mute, G display mode, F (or ⌃⌘F) full screen.

# Installing a release
1. Download Centipede-v1.3-macOS-arm64.dmg (or the .zip) from the [Releases](https://github.com/Redbreva/Centipede/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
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
./package_release.sh 1.3
```

# Layout

| Path | What |
|---|---|
| `Sources/CentipedeCore/GameEngine.swift` | Grid, wyrm movement and splitting, creatures, scoring, waves, healing |
| `Sources/CentipedeCore/GardenPalettes.swift` | The eight wave palettes |
| `Sources/CentipedeApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and the forest-floor shader |
| `Sources/CentipedeApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | Procedural sprite art, glyphs, app icon |
| `Sources/CentipedeApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, side panels, HUD, particles |
| `Sources/CentipedeApp/Audio.swift` | Chip synthesiser and music |
| `Sources/CentipedeApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |

# History

v1.0 of this repository was the initial edition. v1.1 reworked the night-garden art, Metal forest-floor lighting, palettes, scoring, sound and music. v1.2 brings authentic razor-sharp 8-Bit pixel art and an 8×8 arcade bitmap font, scanlined Arcade CRT (matching the 8-bit visuals), sculpted 3D toadstool mushrooms and a crisp obsidian-slate tile floor in Modern HD, and an updated Hi-Res app icon. v1.3 introduces a warm non-square-wave synth with an original 3/4 forest marimba waltz title theme, octave-lower softened SFX, and responsive sidebars that scale cleanly on narrower windows.
