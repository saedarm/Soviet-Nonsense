class_name WindowHazard
extends Node3D
## A window whose shutter rattles (and its light flickers on), then slams open and flings anyone
## in front of it off the wall. Timing scales with difficulty.

const WARN := 0.9
const OPEN := 1.6
const SHUTTER := Color(0.25, 0.42, 0.4)

var side := 1
var period := 8.0
var phase := 0.0
var _t := 0.0
var _state := 0          # 0 closed, 1 warning, 2 open
var _pivot: Node3D
var _lamp: StandardMaterial3D
var _zone: Area3D


func setup(s: int, r: float) -> void:
	side = s
	period = lerpf(6.5, 11.0, r)
	phase = r * period


func _ready() -> void:
	var glass := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(2.2, 1.6, 0.05)
	_lamp = StandardMaterial3D.new()
	_lamp.albedo_color = Facade.GLASS
	_lamp.emission_enabled = true
	_lamp.emission = Color(1.0, 0.5, 0.2)
	_lamp.emission_energy_multiplier = 0.0
	gm.material = _lamp
	glass.mesh = gm
	add_child(glass)
	# shutter hinged on its left edge
	_pivot = Node3D.new()
	_pivot.position = Vector3(-1.1, 0.0, side * 0.08)
	add_child(_pivot)
	var panel := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(2.2, 1.7, 0.08)
	pm.material = Walker.material(SHUTTER)
	panel.mesh = pm
	panel.position = Vector3(1.1, 0.0, 0.0)
	_pivot.add_child(panel)
	# the fling zone covers the window and the pipes either side of it
	_zone = Area3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.6, 3.0, 2.2)
	cs.shape = shape
	_zone.add_child(cs)
	_zone.position = Vector3(0.0, -0.4, side * 1.1)
	add_child(_zone)


func _physics_process(delta: float) -> void:
	_t += delta * Game.diff("window_rate")
	var c := fposmod(_t + phase, period)
	var state := 2 if c > period - OPEN else (1 if c > period - OPEN - WARN else 0)
	if state != _state:
		if state == 1:
			Game.sfx("rattle", global_position, 0.0)
		elif state == 2:
			Game.sfx("window", global_position, 3.0)
			_fling()
		_state = state
	match _state:
		0:
			_pivot.rotation.y = lerpf(_pivot.rotation.y, 0.0, minf(1.0, delta * 4.0))
			_lamp.emission_energy_multiplier = 0.0
		1:
			_pivot.rotation.y = sin(_t * 70.0) * 0.05
			_lamp.emission_energy_multiplier = 1.5 if fmod(_t * 8.0, 1.0) < 0.6 else 0.2
		2:
			_pivot.rotation.y = lerpf(_pivot.rotation.y, -side * 1.75, minf(1.0, delta * 25.0))
			_lamp.emission_energy_multiplier = 1.5


func _fling() -> void:
	for b in _zone.get_overlapping_bodies():
		if b is Player:
			var dir := global_basis * Vector3(randf_range(-0.4, 0.4), 0.35, side)
			b.fling(dir.normalized() * 13.0 * Game.diff("fling"), "A window slammed open in your face.")
