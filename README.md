# BrainQuest: Patrol & Riddles

Cops, detectives and crime riddles brain-teaser for Android (portrait 1080x1920), built with **Godot 4.8 / GDScript**.
Snug Puzzle Studio · package `com.snugpuzzle.brainquest` · Live Ops game id `brainquest`.

## Run it
1. Open the folder in Godot 4.8 and press **F5**. No external art or audio needed.
2. Self-test (solvers, Live Ops resolver, plays every level through the UI):
   ```bash
   godot --headless --path . -- --selftest --offline
   ```
3. Screenshots of every screen (needs a display or `xvfb-run`):
   ```bash
   godot --path . --rendering-driver opengl3 --resolution 1080x1920 -- --selftest --shots=/abs/folder
   ```

## Modes and levels (`data/levels.json`)
| # | Level | Type | Rule / goal |
|---|---|---|---|
| 1 | Metro Highway Escort | Escort | 3 Officers + 3 Robbers, car holds 2. Robbers may never outnumber Officers on a curb. Par 11 |
| 2 | Night Shift Laser Grid | Trick | Lasers are solar-powered: drag the Sun off-screen, then tap the vault |
| 3 | K-9, Suspect & Evidence | Escort | Only the Detective drives. K-9 bites Suspect, Suspect steals Cash when unguarded. Par 7 |
| 4 | Counterfeit Gold Bar | Trick | One weighing on the balance scale, then tap the heavier genuine bar (random each play) |
| 5 | Midnight Alley Escape | Trick | Agents 1/2/5/8 min, 2 at a time, one flashlight, 15 min battery |

The **Daily Patrol Challenge** rotates through `daily_pool` by UTC date. Escort levels are fully data-driven
(`vehicle`, `characters`, `constraints`), and the in-game Hint uses a BFS solver, so new escort levels need no code.

## Structure
```
project.godot            portrait 1080x1920, canvas_items/expand, touch-from-mouse, 4 autoloads
autoload/GameManager.gd  coins, gems, IQ, stars, unlocks, vehicles, daily streak, login calendar, JSON save
autoload/AudioSynth.gd   procedural SFX via AudioStreamGenerator (tap, siren, engine, fanfare, buzzer) + mute
autoload/LiveOps.gd      Snug Live Ops client + resolver (segments, schedules, A/B keys, kill switch)
autoload/Studio.gd       ads pacing, rewarded videos, banner, IAP, review prompt, Firebase A/B + analytics
scripts/UITheme.gd       palette + StyleBoxFlat factories (24 px corners, 6 px "3D" bottom border, bounce)
scripts/Main.gd          CanvasLayer HUD + safe-area margins, bottom nav, screens, modals, toasts
scripts/screens/*        Home, LevelMap, Gameplay, Shop, Profile
scripts/puzzles/*        EscortPuzzleController (river crossing + solver), TrickPuzzleController
scripts/art/*            IconRect, CharacterToken, VehicleNode (procedural placeholders)
tests/SelfTest.gd        automated smoke test (run with -- --selftest)
```

## Swapping in real art
Drop PNGs in and they replace the drawings automatically, with no code changes:
- `assets/sprites/icons/<kind>.png`: coin, gem, iq, hint, star, star_empty, home, map, shop, profile, back, restart, undo, rules, lock, badge, gear, crown, video, chief, detective…
- `assets/sprites/characters/<kind>.png`: officer, robber, detective, k9, suspect, briefcase, agent
- `assets/sprites/vehicles/<style>.png`: patrol_suv, swat_truck, undercover, chopper (side view, facing right)

## Studio must-haves
See `docs/STUDIO_KIT.md`: ads, in-app purchases, review prompt, Firebase A/B testing, daily challenge + rewards,
Live Ops. Ads, IAP and review run in **simulated mode** (clearly labelled test screens) until the Android plugins are added.

## Builds
`.github/workflows/android.yml` runs on GitHub's own machines (free and unlimited because the repo is public):
every push to `main` runs the self-test and puts a debug APK on **releases/tag/test-build**; a `v*` tag also puts
it on that version's release page. No Actions artifacts (only logs on failure, kept 1 day).
Fixed debug keystore: `android/debug.keystore` (public test key, not the Play upload key).
