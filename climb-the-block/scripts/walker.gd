class_name Walker
extends Node3D
## Drives the walking block from Gait. Builds placeholder geometry (boxes) so the game runs before
## any real art exists; swap the meshes for imported models later and keep the logic.
##
## Every part is an AnimatableBody3D moved in _physics_process, so a CharacterBody3D standing on a
## foot, a balcony or the roof is carried along automatically.
## Collision shapes in the "climbable" group can be grabbed (legs, chassis, pipes, rails). Those are
## painted ORANGE so players can read them at a glance: orange = grab, grey = no.

signal touchdown(leg: int, pos: Vector3)
signal liftoff(leg: int, pos: Vector3)

@export var start_time := 0.0
@export var build_facade := true
## Facade layout seed: same seed, same building.
@export var facade_seed := 1961

var t := 0.0
var time_scale := 1.0
var body: AnimatableBody3D
var legs: Array[Dictionary] = []      # per leg: thigh, shin, foot bodies, warning shadow
var _prev_swing: Array[float] = []
var _whined: Array[bool] = []

const CONCRETE := Color(0.55, 0.53, 0.5)
const ORANGE := Color(0.7, 0.32, 0.1)      # climbable
const STEEL := Color(0.3, 0.31, 0.32)


func _ready() -> void:
	t = start_time
	body = _make_body()
	if build_facade:
		Facade.build(body, facade_seed)
	for i in Gait.NLEGS:
		legs.append({
			"thigh": _make_segment(Gait.THIGH, 1.6, ORANGE, 3.5),
			"shin": _make_knee(_make_segment(Gait.SHIN, 1.8, ORANGE)),
			"foot": _make_foot(),
			"shadow": _make_shadow(),
		})
		_prev_swing.append(0.0)
		_whined.append(false)
	Game.settings_changed.connect(_apply_difficulty)
	_apply_difficulty()
	_update(0.0)


func _apply_difficulty() -> void:
	time_scale = Game.diff("walk_speed")


func _physics_process(delta: float) -> void:
	_update(delta * time_scale)


func _update(dt: float) -> void:
	t += dt
	var bt := Gait.body_transform(t)
	body.global_transform = bt
	var inv := bt.affine_inverse()
	for i in Gait.NLEGS:
		var L: Dictionary = Gait.LEGS[i]
		var f := Gait.foot_state(i, t)
		var ankle_w: Vector3 = f.pos
		# hip trunnion swings toward the foot (legs.js), then IK in walker-local space
		var foot_l: Vector3 = inv * ankle_w
		var hip0: Vector3 = L.hip
		var off := Vector2(foot_l.x - hip0.x, foot_l.z - hip0.z)
		off = off.normalized() if off.length() > 0.001 else Vector2.ZERO
		var hip_l := hip0 + Vector3(off.x, 0.0, off.y) * Gait.E_TRUN
		var knee_l := Gait.solve_knee(hip_l, foot_l, Vector3.UP, Gait.THIGH, Gait.SHIN)
		var parts: Dictionary = legs[i]
		_place_segment(parts.thigh, bt * hip_l, bt * knee_l)
		_place_segment(parts.shin, bt * knee_l, ankle_w)
		var foot: AnimatableBody3D = parts.foot
		foot.global_transform = Transform3D(Basis(Vector3.FORWARD, f.pitch), ankle_w)
		var swing: float = f.swing
		_update_warning(i, parts.shadow, ankle_w, swing)
		if _prev_swing[i] > 0.0 and swing == 0.0:
			Game.sfx("stomp", ankle_w, 6.0, randf_range(0.9, 1.05))
			touchdown.emit(i, ankle_w)
		elif _prev_swing[i] == 0.0 and swing > 0.0:
			_whined[i] = false
			liftoff.emit(i, ankle_w)
		_prev_swing[i] = swing


## Stomp warning: a shadow that grows darker and tighter as the foot comes down, plus a
## hydraulic whine just before it lands.
func _update_warning(i: int, shadow: MeshInstance3D, ankle_w: Vector3, swing: float) -> void:
	var k := smoothstep(0.3, 1.0, swing) if swing > 0.0 else 0.0
	shadow.visible = k > 0.01
	if shadow.visible:
		# the ring shrinks onto the real footprint as the foot comes down, pulsing faster near impact
		var r := lerpf(6.5, 3.4, k) / 0.9
		shadow.global_transform = Transform3D(Basis().scaled(Vector3(r, 1.0, r)), Vector3(ankle_w.x, 0.04, ankle_w.z))
		var m := shadow.material_override as StandardMaterial3D
		var pulse := 0.75 + 0.25 * sin(t * lerpf(8.0, 30.0, k))
		m.albedo_color.a = clampf(k * 1.6, 0.0, 1.0) * pulse
	if swing > 0.55 and not _whined[i]:
		_whined[i] = true
		Game.sfx("whine", ankle_w, 2.0, randf_range(0.92, 1.08))


## Which leg does this body belong to? -1 if none (e.g. the block itself).
func leg_of(b: Node) -> int:
	for i in legs.size():
		var p: Dictionary = legs[i]
		if b == p.thigh or b == p.shin or b == p.foot:
			return i
	return -1


# ---------------------------------------------------------------- placeholder geometry

static func material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


## A box mesh + matching collision shape on a body. Returns the shape so callers can tag it.
static func box(parent: Node3D, size: Vector3, center: Vector3, c: Color, climbable := false, collide := true) -> CollisionShape3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = material(c)
	mi.mesh = bm
	mi.position = center
	parent.add_child(mi)
	if not collide:
		return null
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = center
	if climbable:
		cs.add_to_group("climbable")
	parent.add_child(cs)
	return cs


func _new_body(n: String) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.name = n
	b.sync_to_physics = true
	add_child(b)
	return b


func _make_body() -> AnimatableBody3D:
	var b := _new_body("Block")
	# chassis band (climbable, orange), wider than the building so its top is a walkway
	box(b, Vector3(90.0, 4.5, 18.0), Vector3(0.0, -2.25, 0.0), ORANGE, true)
	# the building: 6 floors of 3 m above a 0.7 m plinth; the walls themselves are NOT climbable
	box(b, Vector3(Gait.BODY_LEN, Facade.TOP - Facade.BASE, Facade.WALL_Z * 2.0), Vector3(0.0, (Facade.BASE + Facade.TOP) * 0.5, 0.0), CONCRETE)
	return b


## A leg segment: box of the given length along local -Y from its top joint. Climbable.
## trim_end shortens the collision at the bottom joint (the thigh's knee end), so there's room to
## stand on the knee cap; the visible box stays full length.
func _make_segment(length: float, radius: float, c: Color, trim_end := 0.0) -> AnimatableBody3D:
	var b := _new_body("Segment")
	box(b, Vector3(radius * 2.0, length, radius * 2.0), Vector3(0.0, -length * 0.5, 0.0), c, false, false)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var l := length - trim_end
	shape.size = Vector3(radius * 2.0, l, radius * 2.0)
	cs.shape = shape
	cs.position = Vector3(0.0, -l * 0.5, 0.0)
	cs.add_to_group("climbable")
	b.add_child(cs)
	return b


## A flat cap on top of the shin at the knee: mantle onto it and your grip comes back.
## From there you can walk down the top of the thigh to the hip, then jump to the chassis.
func _make_knee(shin: AnimatableBody3D) -> AnimatableBody3D:
	box(shin, Vector3(4.4, 0.35, 4.4), Vector3(0.0, 0.18, 0.0), STEEL)
	return shin


func _make_foot() -> AnimatableBody3D:
	var b := _new_body("Foot")
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.75
	cm.bottom_radius = 2.75
	cm.height = 1.44
	cm.material = material(STEEL)
	mi.mesh = cm
	mi.position = Vector3(0.0, -Gait.ANKLE_H + 0.72, 0.0)
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 2.75
	shape.height = 1.44
	cs.shape = shape
	cs.position = mi.position
	b.add_child(cs)
	return b


func _make_shadow() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)      # scaled to the warning radius at runtime
	mi.mesh = pm
	# dark centre, a hard red ring at the edge of the danger zone, then nothing
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.9))
	g.set_color(1, Color(0.9, 0.08, 0.05, 0))
	g.add_point(0.62, Color(0, 0, 0, 0.75))
	g.add_point(0.8, Color(0.95, 0.1, 0.05, 1))
	g.add_point(0.9, Color(0.95, 0.1, 0.05, 0.9))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(1, 1, 1, 0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## Point a segment body from joint a (top) to joint b (bottom).
func _place_segment(seg: AnimatableBody3D, a: Vector3, b: Vector3) -> void:
	var y := (a - b).normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	seg.global_transform = Transform3D(Basis(x, y, z), a)
