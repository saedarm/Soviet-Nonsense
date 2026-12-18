extends Node3D
## Game flow: spawn at the saved checkpoint, respawn after death, pause, HUD, the roof finish.

@onready var walker: Walker = $World/Walker
@onready var ground_mesh: MeshInstance3D = $World/Ground/Mesh
@onready var player: Player = $Player

var menus: Menus
var _hud_layer: CanvasLayer
var _grip_bar: ProgressBar
var _grip_fill: StyleBoxFlat
var _info: Label
var _msg: Label
var _msg_time := 0.0
var _won := false

const CHECKPOINT_NAMES := ["The field", "The walkway", "The landing, floor 4", "The roof"]


func _ready() -> void:
	# Main keeps running while paused (for the menu); the world and player stop.
	process_mode = Node.PROCESS_MODE_ALWAYS
	$World.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_hud()
	menus = Menus.new()
	menus.mode = "pause"
	add_child(menus)
	menus.resumed.connect(_resume)
	menus.restart_requested.connect(func() -> void:
		_resume()
		respawn())
	player.died.connect(_on_died)
	player.checkpoint_reached.connect(_on_checkpoint)
	player.message.connect(flash)
	Game.apply_settings()
	Game.play_music("game")
	respawn()
	if Game.save.checkpoint == 0:
		flash("A housing block is walking toward you. Get on it.\nJump onto a foot, then grab the orange leg.", 6.0)
	_capture_mouse()


func respawn() -> void:
	var cp: int = Game.save.checkpoint
	if cp > 0:
		player.respawn(walker.body.global_transform * (Game.save.cp_pos as Vector3) + Vector3.UP * 0.3)
	else:
		var origin := Gait.body_transform(walker.t).origin
		player.respawn(Vector3(origin.x + 75.0, 0.5, 30.0))


func flash(text: String, secs := 2.5) -> void:
	_msg.text = text
	_msg_time = secs


func _capture_mouse() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("pause"):
		get_tree().paused = true
		_hud_layer.visible = false
		menus.show_menu()
	elif event is InputEventMouseButton and event.pressed:
		_capture_mouse()


func _resume() -> void:
	menus.hide_menu()
	_hud_layer.visible = true
	get_tree().paused = false
	_capture_mouse()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if Input.is_action_just_pressed("restart"):
		respawn()
	if not _won and not player.dead:
		Game.save.run_time += delta
	var p := player.global_position
	ground_mesh.global_position = Vector3(snappedf(p.x, 20.0), 0.0, snappedf(p.z, 20.0))
	_update_hud(delta)


func _on_died(reason: String) -> void:
	Game.save.deaths += 1
	Game.write_save()
	flash(reason, 2.0)
	await get_tree().create_timer(2.0).timeout
	respawn()


func _on_checkpoint(cp: Checkpoint) -> void:
	if cp.index <= Game.save.checkpoint:
		return
	Game.save.checkpoint = cp.index
	Game.save.cp_pos = walker.body.global_transform.affine_inverse() * player.global_position
	Game.sfx("checkpoint")
	if cp.index == 3:
		_finish()
	else:
		flash("CHECKPOINT: " + cp.title, 3.0)
	Game.write_save()


func _finish() -> void:
	_won = true
	var t: float = Game.save.run_time
	if Game.save.best_time <= 0.0 or t < Game.save.best_time:
		Game.save.best_time = t
	flash("YOU MADE IT TO THE ROOF in %s (%d deaths).\nFlat 7B is down the stairwell. (The ending comes in phase 3.)" % [_fmt(t), Game.save.deaths], 12.0)


static func _fmt(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	_hud_layer = layer
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	_msg = Label.new()
	_msg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_msg.position = Vector2(-500, 90)
	_msg.size = Vector2(1000, 120)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.add_theme_font_size_override("font_size", 26)
	_msg.add_theme_color_override("font_shadow_color", Color.BLACK)
	_msg.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(_msg)

	_info = Label.new()
	_info.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_info.position = Vector2(24, -78)
	_info.add_theme_font_size_override("font_size", 17)
	_info.add_theme_color_override("font_shadow_color", Color.BLACK)
	root.add_child(_info)

	_grip_bar = ProgressBar.new()
	_grip_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_grip_bar.position = Vector2(24, -44)
	_grip_bar.size = Vector2(280, 16)
	_grip_bar.show_percentage = false
	_grip_bar.max_value = Player.GRIP_MAX
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	_grip_fill = StyleBoxFlat.new()
	_grip_fill.bg_color = Color(0.9, 0.7, 0.35)
	_grip_bar.add_theme_stylebox_override("background", bg)
	_grip_bar.add_theme_stylebox_override("fill", _grip_fill)
	root.add_child(_grip_bar)


func _update_hud(delta: float) -> void:
	_grip_bar.value = player.grip
	_grip_fill.bg_color = Color(0.85, 0.25, 0.15) if player.grip < 25.0 else (Color(0.55, 0.8, 0.4) if player.resting else Color(0.9, 0.7, 0.35))
	_grip_bar.visible = player.grip < Player.GRIP_MAX - 0.5 or player.is_climbing()
	var where := "climbing" if player.is_climbing() else ("airborne" if player.state == Player.AIR else "on foot")
	_info.text = "%s   height %.1f m   %s   checkpoint: %s   %s" % [
		_fmt(Game.save.run_time), maxf(0.0, player.global_position.y), where,
		CHECKPOINT_NAMES[Game.save.checkpoint], Game.settings.difficulty.capitalize()]
	_msg_time -= delta
	_msg.modulate.a = clampf(_msg_time * 2.0, 0.0, 1.0)
