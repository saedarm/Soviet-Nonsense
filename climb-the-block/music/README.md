# Music

Drop your tracks in this folder: `.mp3`, `.ogg` or `.wav`. Godot imports them the next time the
editor opens the project, and they are packed into exports automatically.

- Names starting with `menu` play on the title screen, e.g. `menu_theme.mp3`.
- Everything else plays in-game, in name order, then loops back to the first. Prefix numbers to set
  the order: `01_field.mp3`, `02_facade.mp3`.
- No menu track? The in-game tracks play there too (and the other way round).
- Volume is the "Music" slider in Settings > Audio.

If you use someone else's music, put the credit in `CREDITS.md` next to the tracks. (The film's track,
"The Long Dark" by Scott Buckley, is CC-BY 4.0, so you can copy `../../audio/music/the_long_dark.mp3`
here as long as you credit him.)
