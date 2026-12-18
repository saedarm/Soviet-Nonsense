# Climb the Block

A third-person climbing game built on the walking apartment block from this repo's three.js film.
The building walks across a muddy field; you start in the mud and have to get to the roof: onto a
foot, up a leg, onto the facade, up past the balconies and windows. Godot 4.8, GDScript.

The walk is the same math as the film: `scripts/gait.gd` is a port of [`../src/gait.js`](../src/gait.js),
so the block moves exactly as it does in the film, the same way every run.

**Building, Rider setup and exporting the .exe: see [BUILDING.md](BUILDING.md).**
Music: drop tracks in [`music/`](music/README.md).

## What's here

```
project.godot          settings, input map (keyboard/mouse + gamepad), Game autoload
export_presets.cfg     Windows .exe and Web presets (tests/ excluded from exports)
scenes/main_menu.tscn  title screen (the block walks behind the menu) - the game starts here
scenes/main.tscn       the game: world + player; HUD, pause menu and checkpoints are added in code
scenes/world.tscn      sky/fog, sun, ground, the walking block (shared by menu and game)
scenes/player.tscn     player body + spring-arm camera
scripts/game.gd        autoload: settings, difficulty presets, save file, audio buses, sfx, rumble
scripts/gait.gd        the walk math (pure functions of time), ported from Soviet-Nonsense
scripts/walker.gd      moves the block and its 8 legs; stomp warning shadows + whine
scripts/facade.gd      seeded facade: pipes, balconies, service ledge, windows, checkpoints
scripts/window_hazard.gd  shutters that rattle, then slam open and fling you
scripts/checkpoint.gd  saves progress when you stand in it
scripts/player.gd      run, jump, climb, mantle, lunge, grip meter, hazards
scripts/main.gd        game flow: respawn, pause, HUD, roof finish
scripts/menus.gd       main / pause / settings menus (built in code)
sounds/                synthesized placeholder sound effects
music/                 drop your own tracks here (see music/README.md)
BUILDING.md            install, Rider setup, exporting the .exe and web build
tests/                 phase1_test.tscn (behaviour checks), shots.tscn (screenshots)
```

## How it plays

- **Orange = grab it. Grey concrete = you can't.** Walk or jump into anything orange to grab it.
- The route: jump onto a planted foot, climb the shin, stand on the **knee cap** (grip refills),
  walk down the thigh to the hip, jump to the chassis or a first-floor balcony, then up the facade
  by drainpipes, balcony rails and the floor-2 service ledge. Some pipes have missing sections:
  go sideways or lunge.
- **Grip** drains while you hang (faster when moving or sprint-climbing) and refills when you stand.
  At zero you let go.
- **Stomps**: a red ring on the ground shrinks onto where a foot will land, with a hydraulic whine.
  Under it when it lands = squashed. Holding the leg that stomps costs a chunk of grip.
- **Windows** with teal shutters rattle and flash, then slam open and fling you off the wall.
- **Checkpoints** (saved to disk): the walkway, the red-lamp landing on floor 4, the roof. They
  only save while you're standing, so respawns are always on solid footing.
- Falls over about 7.5 m kill you (difficulty changes this).

## Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move / climb | WASD | Left stick |
| Look | Mouse | Right stick |
| Jump (while climbing: lunge; with a direction, lunge that way) | Space | A |
| Sprint (faster climbing, more grip used) | Shift | L3 |
| Grab (also automatic when you move into orange) | E | RB |
| Let go | C | B |
| Restart from checkpoint | R | Back |
| Pause | Esc | Start |

Grapple (right mouse / RT) and Interact (F / X) are mapped for phase 2. Keyboard and mouse
bindings can be changed in Settings > Controls.

## Settings

Gameplay: difficulty (Easy / Normal / Hard), assist mode (infinite grip), camera shake, rumble.
Controls: mouse and stick sensitivity, invert Y, key remapping. Video: field of view, quality,
fullscreen. Audio: master, music, effects. Saved to `user://settings.cfg`; progress to `user://save.cfg`
(on Windows: `%APPDATA%\Godot\app_userdata\Climb the Block\`).

Difficulty presets live at the top of `scripts/game.gd`.

## Tests

See [BUILDING.md](BUILDING.md#7-run-the-tests).

## Roadmap

- Phase 1 (done): climbing, grip, stomp warnings, windows, checkpoints + save, difficulty, menus,
  settings, key remapping, rumble, placeholder sounds.
- Phase 2: upgrades (ration coupons for gloves, boots, grapple, sledgehammer), breakable walls and
  secret passages, obstacles per zone, landmarks on the facade.
- Phase 3: animations, voice grunts, music, dialogue, the flat 7B ending, the art pass (PS1 look),
  camera tuning per zone.
