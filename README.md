# Centipede (macOS Native Edition)

A standalone, native macOS recreation of the 1981 Atari arcade classic **Centipede**, built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

## Features

- **Authentic 1981 Arcade Gameplay**:
  - **30 × 32** vertical arcade grid (`15:16` cabinet proportions) with 4-hit destructible mushrooms (`1 pt`) and 12 cycling Atari wave color palettes.
  - **Splitting Centipedes**: Shooting a body segment (`10 pts`) plants a mushroom and promotes the trailing segment into a new head (`100 pts`); Wave 2+ introduces additional fast solo heads.
  - **Poisoned Mushrooms & Scorpions**: Scorpions (`1,000 pts`, Wave 3+) poison mushrooms in their row; any centipede touching a poisoned mushroom plunges straight down into the player zone.
  - **Fleas** (`200 pts`, Wave 2+): Drop down when player-zone mushrooms run low; 1st hit doubles speed, 2nd hit destroys.
  - **Spiders** (`300 / 600 / 900 pts`): Distance-based scoring with floating popups and mushroom-eating behavior.
  - **Death Regeneration & Extra Lives**: Losing a life restores every damaged/poisoned mushroom for `5 pts` each; Extra Life awarded every `12,000 pts`; persistent Top-8 3-initial high-score table (`~/Library/Application Support/Centipede/highscores.json`).
- **Two-Pass Retina Metal Renderer**:
  - `1440×1536` `rgba16Float` HDR offscreen pipeline at up to 120 FPS with multi-ring phosphor bloom and three display modes (`G` or **View** menu): **Phosphor HD**, **Arcade CRT**, and **Pure Crisp**.
- **Native 48 kHz Stereo POKEY-Inspired Audio**:
  - Real-time procedural synthesis with 17-bit LFSR noise, rhythmic centipede march, panned Spider warble & Scorpion buzz, laser chirps, mushroom regen chimes, and Extra Life fanfare.
- **Full Multi-Device Controls**:
  - **Mouse / Trackpad**: 1:1 Atari Trak-Ball style movement inside the bottom player zone; Left or Right click (or hold) for rapid fire.
  - **Keyboard**: `Arrow Keys` or `WASD` to move (`Shift` for slow precision), `Space`/`Z`/`J`/`Return` to fire (hold for rapid-fire), `P`/`Esc` Pause, `G` Cycle Display Mode, `M` Mute, `F` Fullscreen.
  - **PS5 DualSense / DualShock 4 & Xbox Wireless (Bluetooth)**: Left/Right stick or D-pad to move; `Cross`/`A`, `R2`/`RT`, `R1`/`RB`, `Square`/`X`, or `L2`/`LT` to rapid-fire; `Options`/`Menu` to pause; plus `CoreHaptics` rumble and wave-reactive DualSense lightbar colors.

## Building & Running

```zsh
./bundle_app.sh
open "Centipede.app"
```

### Run Unit Tests
```zsh
swift test
```
