# Building Climb the Block

Everything you need to open, edit, run and export the game on Windows.

## 1. Install

- **Godot 4.8, standard build.** From godotengine.org, the plain "Godot Engine" download, *not* the
  ".NET" one (this project is GDScript). It's a zip with `Godot_v4.8-stable_win64.exe` inside; no
  installer, unzip it anywhere (e.g. `C:\Tools\Godot\`).
- **JetBrains Rider** (free for non-commercial use). GDScript and Godot support are bundled.

## 2. Open the project

1. Start Godot. In the Project Manager: **Import** → pick `climb-the-block/project.godot` → Import & Edit.
   The first open imports the sounds and music (a few seconds).
2. Press **F5** (or the ▶ button) to play. The game starts at the title screen.

## 3. Set up Rider

1. In Rider: **File → Open** → the `climb-the-block` folder.
   Once Godot has opened the project at least once, Rider finds the Godot editor and adds a run
   configuration, so you can run and debug from Rider too.
2. In Godot: **Editor → Editor Settings → Text Editor → External**
   - Use External Editor: **on**
   - Exec Path: your `rider64.exe` (e.g. `C:\Program Files\JetBrains\JetBrains Rider 2026.x\bin\rider64.exe`)
   - Exec Flags: `{project} --line {line} {file}`
3. Still in Editor Settings (switch on **Advanced Settings** at the top), turn on:
   - Text Editor → Behavior → **Auto Reload Scripts on External Change**
   - Interface → Editor → **Save on Focus Loss**
   - Interface → Editor → **Import Resources When Unfocused**

   JetBrains' "Rider Integration" add-on for the Godot editor can apply these for you instead.
4. Keep the Godot editor open while you write code. Rider talks to it for autocomplete, docs and
   warnings. (Rider's Godot settings can start a background language server instead if you'd rather
   not keep Godot open.)

Double-clicking a script in Godot now opens it in Rider at the right line.

## 4. Export a Windows .exe

First time only: **Editor → Manage Export Templates → Download and Install** (templates must match
your Godot version exactly, 4.8).

Then **Project → Export → Windows Desktop → Export Project**. You get one file:

```
climb-the-block/build/windows/ClimbTheBlock.exe
```

The game data is embedded in it, so that single file is all you send or upload. The `build/` folder is
git-ignored.

From the command line (from the `climb-the-block` folder):

```
Godot_v4.8-stable_win64.exe --headless --path . --export-release "Windows Desktop" build/windows/ClimbTheBlock.exe
```

The exe isn't code-signed, so Windows SmartScreen may warn on first run: **More info → Run anyway**.

## 5. Export for the web (itch.io)

**Project → Export → Web → Export Project** writes `build/web/`. To upload to itch.io, zip the
*contents* of that folder (index.html at the top level) and upload as an HTML game.

To try it locally it has to be served over http; opening `index.html` directly won't work:

```
python -m http.server 8000 -d build/web
```

then open http://localhost:8000.

## 6. Music

Drop `.mp3` / `.ogg` / `.wav` files into `climb-the-block/music/`. Names starting with `menu` play on the
title screen, the rest play in-game in name order. See `music/README.md`.

## 7. Run the tests

```
Godot_v4.8-stable_win64.exe --headless --path . --fixed-fps 60 res://tests/phase1_test.tscn
```

A bot climbs every route (leg → knee cap → thigh → balcony, chassis → walkway, drainpipe → roof) and
checks window flings, checkpoint respawns, settings, key rebinding and the menus, printing each result.
`tests/` is left out of exports.

## Troubleshooting

- **"No export template found"**: step 4, Manage Export Templates. The version must be 4.8.
- **Keys do nothing after rebinding**: Settings → Controls → Reset bindings. (Settings live in
  `%APPDATA%\Godot\app_userdata\Climb the Block\settings.cfg`; delete it to reset everything.)
- **Start over from the beginning**: title screen → New game (or delete `save.cfg` in the same folder).
- **Rider shows no GDScript completion**: open the Godot editor on the project, or switch Rider to
  start the language server itself in its Godot settings.
