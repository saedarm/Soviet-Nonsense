extends Node
## Autoload "Game": settings, difficulty, save file, audio buses, sound effects, rumble.
## Settings live in user://settings.cfg, progress in user://save.cfg.

signal settings_changed

const SETTINGS_PATH := "user://settings.cfg"
const SAVE_PATH := "user://save.cfg"

## Difficulty presets. Every gameplay number that difficulty touches is read from here.
const DIFFICULTY := {
	"easy":   {"grip_drain": 0.6, "stomp_cost": 8.0, "fatal_fall": 22.0, "fling": 0.75, "window_rate": 0.6, "walk_speed": 0.85},
	"normal": {"grip_drain": 1.0, "stomp_cost": 20.0, "fatal_fall": 15.5, "fling": 1.0,  "window_rate": 1.0, "walk_speed": 1.0},
	"hard":   {"grip_drain": 1.4, "stomp_cost": 32.0, "fatal_fall": 12.5, "fling": 1.3,  "window_rate": 1.5, "walk_speed": 1.15},
}

## Actions the player can rebind (keyboard/mouse side only; gamepad stays as mapped).
const REBINDABLE := ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint",
	"grab", "let_go", "grapple", "interact", "restart"]

var settings := {
	"difficulty": "normal",
	"assist_infinite_grip": false,
	"mouse_sens": 1.0,        # multiplier
	"stick_sens": 1.0,
	"invert_y": false,
	"fov": 70.0,
	"vol_master": 0.8,
	"vol_music": 0.7,
	"vol_sfx": 0.9,
	"camera_shake": true,
	"rumble": true,
	"quality": "high",        # low / medium / high
	"fullscreen": false,
	"keys": {},               # action -> {"key": physical_keycode} or {"mouse": button_index}
}

## Progress. checkpoint 0 = the field.
var save := {"checkpoint": 0, "cp_pos": Vector3.ZERO, "run_time": 0.0, "best_time": 0.0, "deaths": 0}

var _sounds := {}

## Music: drop .mp3 / .ogg / .wav files into res://music/. Names starting with "menu" play on the
## title screen; everything else plays in-game, in name order, looping through the list.
const MUSIC_DIR := "res://music"
var _music: AudioStreamPlayer
var _tracks := {"menu": [], "game": []}
var _music_mode := ""
var _track_i := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_load_sounds()
	_load_music()
	load_settings()
	load_save()
	apply_settings()


# ---------------------------------------------------------------- difficulty

func diff(key: String) -> float:
	return DIFFICULTY[settings.difficulty][key]


# ---------------------------------------------------------------- settings

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) != OK:
		return
	for k in settings:
		settings[k] = cf.get_value("settings", k, settings[k])


func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings:
		cf.set_value("settings", k, settings[k])
	cf.save(SETTINGS_PATH)


func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	apply_settings()
	save_settings()


func apply_settings() -> void:
	_set_bus("Master", settings.vol_master)
	_set_bus("Music", settings.vol_music)
	_set_bus("SFX", settings.vol_sfx)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	var vp := get_viewport()
	if vp == null:
		return
	match settings.quality:
		"low":
			vp.scaling_3d_scale = 0.6
			vp.msaa_3d = Viewport.MSAA_DISABLED
		"medium":
			vp.scaling_3d_scale = 0.8
			vp.msaa_3d = Viewport.MSAA_DISABLED
		_:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
	for sun in get_tree().get_nodes_in_group("sun"):
		sun.shadow_enabled = settings.quality != "low"
	_apply_keys()
	settings_changed.emit()


func rebind(action: String, event: InputEvent) -> void:
	if event is InputEventKey:
		settings.keys[action] = {"key": event.physical_keycode}
	elif event is InputEventMouseButton:
		settings.keys[action] = {"mouse": event.button_index}
	apply_settings()
	save_settings()


func reset_keys() -> void:
	settings.keys = {}
	InputMap.load_from_project_settings()
	apply_settings()
	save_settings()


## Readable name of the current keyboard/mouse binding for an action.
func binding_text(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode)
		if e is InputEventMouseButton:
			return ["", "Left mouse", "Right mouse", "Middle mouse"][clampi(e.button_index, 0, 3)] if e.button_index <= 3 else "Mouse %d" % e.button_index
	return "-"


func _apply_keys() -> void:
	for action in settings.keys:
		if not InputMap.has_action(action):
			continue
		for e in InputMap.action_get_events(action):
			if e is InputEventKey or e is InputEventMouseButton:
				InputMap.action_erase_event(action, e)
		var b: Dictionary = settings.keys[action]
		var ev: InputEvent
		if b.has("key"):
			ev = InputEventKey.new()
			ev.physical_keycode = b.key
		else:
			ev = InputEventMouseButton.new()
			ev.button_index = b.mouse
		ev.device = -1
		InputMap.action_add_event(action, ev)


# ---------------------------------------------------------------- save

func load_save() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	for k in save:
		save[k] = cf.get_value("run", k, save[k])


func write_save() -> void:
	var cf := ConfigFile.new()
	for k in save:
		cf.set_value("run", k, save[k])
	cf.save(SAVE_PATH)


func new_game() -> void:
	save.checkpoint = 0
	save.cp_pos = Vector3.ZERO
	save.run_time = 0.0
	save.deaths = 0
	write_save()


# ---------------------------------------------------------------- audio

func _ensure_buses() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")


func _set_bus(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))


func _load_sounds() -> void:
	for n in ["stomp", "whine", "slap", "land", "window", "rattle", "click", "checkpoint", "splat"]:
		var path := "res://sounds/%s.wav" % n
		if ResourceLoader.exists(path):
			_sounds[n] = load(path)


## Play a one-shot sound. With a position it is 3D (fades with distance), without it is flat.
func sfx(name: String, at: Variant = null, volume_db := 0.0, pitch := 1.0) -> void:
	if not _sounds.has(name):
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var p: Node
	if at is Vector3:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 18.0
		p3.max_distance = 220.0
		p3.volume_db = volume_db
		p3.pitch_scale = pitch
		p3.stream = _sounds[name]
		p3.bus = "SFX"
		scene.add_child(p3)
		p3.global_position = at
		p = p3
		p3.play()
	else:
		var p2 := AudioStreamPlayer.new()
		p2.volume_db = volume_db
		p2.pitch_scale = pitch
		p2.stream = _sounds[name]
		p2.bus = "SFX"
		scene.add_child(p2)
		p = p2
		p2.play()
	p.connect("finished", p.queue_free)


# ---------------------------------------------------------------- music

func _load_music() -> void:
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.finished.connect(_next_track)
	add_child(_music)
	if not DirAccess.dir_exists_absolute(MUSIC_DIR):
		return
	# list_directory sees imported files in exported builds too (plain DirAccess would not)
	for f in ResourceLoader.list_directory(MUSIC_DIR):
		if f.get_extension().to_lower() in ["mp3", "ogg", "wav"]:
			_tracks["menu" if f.to_lower().begins_with("menu") else "game"].append(MUSIC_DIR + "/" + f)
	for k in _tracks:
		_tracks[k].sort()
	print("Music: %d menu track(s), %d game track(s) in %s" % [_tracks.menu.size(), _tracks.game.size(), MUSIC_DIR])


## "menu" or "game". If there's no track for that mode, the other mode's tracks are used.
func play_music(mode: String) -> void:
	if mode == _music_mode and _music.playing:
		return
	_music_mode = mode
	_track_i = 0
	_start_track()


func _playlist() -> Array:
	var list: Array = _tracks.get(_music_mode, [])
	return list if not list.is_empty() else _tracks["game" if _music_mode == "menu" else "menu"]


func _start_track() -> void:
	var list := _playlist()
	if list.is_empty():
		_music.stop()
		return
	_music.stream = load(list[_track_i % list.size()])
	_music.play()


func _next_track() -> void:
	_track_i += 1
	_start_track()


func rumble(weak: float, strong: float, secs: float) -> void:
	if not settings.rumble:
		return
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), secs)
