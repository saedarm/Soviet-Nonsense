class_name Player
extends CharacterBody3D
## Third-person player: run, jump, climb, mantle, lunge, grip meter.
##
## Climbing works on any collision shape in the "climbable" group (orange things). The grab point is
## stored in the local space of whatever you're holding, so a swinging leg or the walking block
## carries you with it. Moving re-probes the surface each step, so you can climb from shin to thigh,
## or from a pipe onto a rail, and mantle over any top edge you reach.

signal died(reason: String)
signal checkpoint_reached(cp: Checkpoint)
signal message(text: String)

@export var walker: Walker

enum { GROUND, AIR, CLIMB }

const GRAVITY := 16.0
const RUN := 6.5
const SPRINT := 9.5
const JUMP_V := 7.6
const ACCEL := 14.0
const AIR_ACCEL := 3.0
const COYOTE := 0.12
const CLIMB_SPEED := 2.6
const GRIP_MAX := 100.0
const REACH := 0.95
const HANG := 1.25            # chest height above the feet
const BODY_OUT := 0.45        # chest distance from the surface while climbing

@onready var model: Node3D = $Model
@onready var pivot: Node3D = $CamPivot
@onready var arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var cam: Camera3D = $CamPivot/SpringArm3D/Camera3D

var state := GROUND
var dead := false
var grip := GRIP_MAX
var resting := false          # grip is refilling (on solid footing)
var yaw := -0.5
var pitch := -0.25

var _coyote := 0.0
var _fall_speed := 0.0
var _grab_cd := 0.0
var _leap_t := 0.0            # after a lunge, keep trying to grab in this direction
var _leap_dir := Vector3.ZERO
var _mouse_idle := 99.0
var _climb_body: CollisionObject3D
var _climb_local := Vector3.ZERO
var _climb_nlocal := Vector3.BACK
var _climb_n := Vector3.BACK
var _anchor_shape := -1


func _ready() -> void:
	arm.add_excluded_object(get_rid())
	if walker:
		walker.touchdown.connect(_on_touchdown)
	Game.settings_changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	cam.fov = Game.settings.fov


func respawn(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	state = AIR
	_climb_body = null
	dead = false
	grip = GRIP_MAX
	model.rotation = Vector3.ZERO


func is_climbing() -> bool:
	return state == CLIMB


# ---------------------------------------------------------------- camera

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := 0.0025 * float(Game.settings.mouse_sens)
		yaw -= event.relative.x * s
		pitch -= event.relative.y * s * (-1.0 if Game.settings.invert_y else 1.0)
		_mouse_idle = 0.0


func _look(delta: float) -> void:
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length() > 0.05:
		_mouse_idle = 0.0
	var ss := float(Game.settings.stick_sens)
	yaw -= look.x * 2.6 * ss * delta
	pitch -= look.y * 2.1 * ss * delta * (-1.0 if Game.settings.invert_y else 1.0)
	_mouse_idle += delta
	# while climbing, swing round behind the player's back unless the player is steering the camera
	if state == CLIMB and _mouse_idle > 0.8:
		yaw = lerp_angle(yaw, atan2(_climb_n.x, _climb_n.z), minf(1.0, delta * 1.8))
		pitch = lerpf(pitch, -0.15, minf(1.0, delta))
	pitch = clampf(pitch, -1.3, 0.6)
	pivot.rotation = Vector3(pitch, yaw, 0.0)
	if walker and Game.settings.camera_shake:
		var s := Gait.shake(walker.t, global_position)
		cam.h_offset = s.x
		cam.v_offset = s.y
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


# ---------------------------------------------------------------- main step

func _physics_process(delta: float) -> void:
	_look(delta)
	if dead:
		return
	_grab_cd -= delta
	_leap_t -= delta
	if state == CLIMB:
		_climb(delta)
	else:
		_move(delta)
	if state != CLIMB:
		_check_squash()


func _wish() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return Basis(Vector3.UP, yaw) * Vector3(input.x, 0.0, input.y)


func _move(delta: float) -> void:
	var wish := _wish()
	var speed := SPRINT if Input.is_action_pressed("sprint") else RUN
	var on_floor := is_on_floor()
	resting = on_floor
	if on_floor:
		_coyote = COYOTE
		grip = minf(GRIP_MAX, grip + 35.0 * delta)
	else:
		_coyote -= delta
		velocity.y -= GRAVITY * delta
	if Input.is_action_just_pressed("jump") and _coyote > 0.0:
		velocity.y = JUMP_V
		_coyote = 0.0

	var accel := ACCEL if on_floor else AIR_ACCEL
	var horiz := Vector3(velocity.x, 0.0, velocity.z).lerp(wish * speed, minf(1.0, accel * delta))
	velocity.x = horiz.x
	velocity.z = horiz.z

	_fall_speed = -velocity.y
	var was_airborne := not on_floor
	move_and_slide()
	state = GROUND if is_on_floor() else AIR
	if was_airborne and state == GROUND:
		if _fall_speed > Game.diff("fatal_fall"):
			die("SPLAT. That was a long way down.")
			return
		if _fall_speed > 6.0:
			Game.sfx("land", global_position, -6.0 + _fall_speed * 0.4)
			Game.rumble(0.2, 0.35, 0.15)

	if wish.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-wish.x, -wish.z), minf(1.0, 12.0 * delta))

	# grabbing: walk or jump into something orange, hold Grab, or keep reaching after a lunge
	if _grab_cd <= 0.0 and grip > 5.0:
		var dirs: Array[Vector3] = []
		if _leap_t > 0.0:
			dirs.append(_leap_dir)
		if wish.length() > 0.3:
			dirs.append(wish.normalized())
		if Input.is_action_pressed("grab") or (state == AIR and Game.settings.assist_infinite_grip):
			dirs.append(-model.global_basis.z)
			dirs.append(Basis(Vector3.UP, yaw) * Vector3.FORWARD)
		for d in dirs:
			if _try_grab(d):
				break


# ---------------------------------------------------------------- climbing

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _is_climbable(hit: Dictionary) -> bool:
	if hit.is_empty():
		return false
	var co := hit.collider as CollisionObject3D
	if co == null:
		return false
	var node := co.shape_owner_get_owner(co.shape_find_owner(hit.shape))
	return node is Node and (node as Node).is_in_group("climbable")


## A fan of rays across the body's width and height, so thin pipes and rails are easy to catch.
func _try_grab(dir: Vector3) -> bool:
	var side := dir.cross(Vector3.UP).normalized()
	for h: float in [HANG, 1.7, 0.8]:
		for o: float in [0.0, -0.25, 0.25, -0.5, 0.5]:
			var from := global_position + Vector3.UP * h + side * o
			var hit := _ray(from, from + dir * REACH)
			if not _is_climbable(hit):
				continue
			_set_anchor(hit)
			state = CLIMB
			velocity = Vector3.ZERO
			_leap_t = 0.0
			Game.sfx("slap", hit.position, -4.0, randf_range(0.9, 1.1))
			_place_on_anchor()
			return true
	return false


func _set_anchor(hit: Dictionary) -> void:
	_climb_body = hit.collider
	_anchor_shape = hit.shape
	var inv := _climb_body.global_transform.affine_inverse()
	_climb_local = inv * (hit.position as Vector3)
	_climb_nlocal = (inv.basis * (hit.normal as Vector3)).normalized()
	# keep the hold point inset from a box's edges, so the next probe can't slip past a corner
	# (and so you hang centred on thin pipes and rails)
	var owner := _climb_body.shape_owner_get_owner(_climb_body.shape_find_owner(hit.shape)) as CollisionShape3D
	if owner and owner.shape is BoxShape3D:
		var half: Vector3 = (owner.shape as BoxShape3D).size * 0.5
		var to_shape := owner.transform.affine_inverse()
		var p := to_shape * _climb_local
		var ns := (to_shape.basis * _climb_nlocal).normalized()
		for ax in 3:
			if absf(ns[ax]) < 0.5:
				var lim := half[ax] - minf(0.35, half[ax] * 0.45)
				p[ax] = clampf(p[ax], -lim, lim)
		_climb_local = owner.transform * p


func _anchor() -> Vector3:
	return _climb_body.global_transform * _climb_local


func _anchor_normal() -> Vector3:
	return (_climb_body.global_basis * _climb_nlocal).normalized()


func _climb(delta: float) -> void:
	if not is_instance_valid(_climb_body):
		_release(Vector3.ZERO, 0.3)
		return
	var a := _anchor()
	var n := _anchor_normal()
	_climb_n = n
	var up_t := Vector3.UP - n * n.dot(Vector3.UP)
	if up_t.length() < 0.2:
		up_t = _climb_body.global_basis.y - n * n.dot(_climb_body.global_basis.y)
	up_t = up_t.normalized()
	var right_t := up_t.cross(n).normalized()
	var iv := Input.get_vector("move_left", "move_right", "move_back", "move_forward")   # x right, y up
	var sprint := Input.is_action_pressed("sprint")
	var moving := iv.length() > 0.1
	resting = false

	if moving:
		var speed := CLIMB_SPEED * (1.6 if sprint else 1.0)
		var step := (right_t * iv.x + up_t * iv.y) * speed * delta
		var target := a + step
		var hit := _ray(target + n * 0.6, target - n * 0.7)
		var advanced := false
		if _is_climbable(hit) and (hit.normal as Vector3).dot(n) > 0.3:
			_set_anchor(hit)
			# the hold point is kept inset from edges, so a clamped move means we're at an edge
			advanced = (_anchor() - a).dot(step) > step.length_squared() * 0.3
			if randf() < delta * 2.5:
				Game.sfx("slap", target, -12.0, randf_range(0.9, 1.15))
		if not advanced:
			# reach a little further: is there another climbable piece just past this edge?
			var further := a + step.normalized() * 0.55
			var hit2 := _ray(further + n * 0.6, further - n * 0.7)
			if _is_climbable(hit2) and (hit2.normal as Vector3).dot(n) > 0.3 and (hit2.collider != _climb_body or hit2.shape != _anchor_shape):
				_set_anchor(hit2)
				advanced = true
		if not advanced and iv.y > 0.3 and _try_mantle(target, n, up_t):
			return
		# otherwise you're at the edge of what you can hold: stay put

	if not Game.settings.assist_infinite_grip:
		var drain := (6.0 * (1.8 if sprint else 1.0)) if moving else 2.5
		grip -= drain * Game.diff("grip_drain") * delta
	if grip <= 0.0:
		grip = 0.0
		_release(n * 1.0, 0.6)
		message.emit("Your grip gave out.")
		return

	if Input.is_action_just_pressed("jump") and grip > 10.0:
		grip -= 10.0
		if absf(iv.x) > 0.3:      # lunge sideways along the wall
			_release(right_t * signf(iv.x) * 6.0 + up_t * 3.5 + n * 1.0, 0.12)
			_leap(-n)
		elif iv.y > 0.3:          # lunge up
			_release(up_t * 7.0 + n * 0.8, 0.12)
			_leap(-n)
		else:                     # push off the wall
			_release(n * 5.5 + Vector3.UP * 4.5, 0.35)
		return
	if Input.is_action_just_pressed("let_go"):
		_release(n * 1.5, 0.5)
		return
	_place_on_anchor()


func _leap(toward: Vector3) -> void:
	_leap_t = 0.7
	_leap_dir = toward


func _place_on_anchor() -> void:
	var a := _anchor()
	var n := _anchor_normal()
	global_position = a + n * BODY_OUT - Vector3.UP * HANG
	velocity = Vector3.ZERO
	model.rotation = Vector3(0.0, atan2(n.x, n.z), 0.0)     # face the surface


## Pull yourself over a top edge onto whatever is behind it, if there's room to stand.
func _try_mantle(target: Vector3, n: Vector3, up_t: Vector3) -> bool:
	var over := target + up_t * 0.6 - n * 0.7 + Vector3.UP * 1.0
	var hit := _ray(over, over + Vector3.DOWN * 3.2)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return false
	var stand: Vector3 = hit.position
	if stand.y < target.y - 1.6:    # e.g. over a balcony railing and down onto the slab
		return false
	if not _room_to_stand(stand):
		return false
	global_position = stand + Vector3.UP * 0.05
	state = AIR
	velocity = Vector3.ZERO
	_climb_body = null
	_grab_cd = 0.4
	Game.sfx("land", stand, -8.0)
	return true


func _room_to_stand(feet: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), feet + Vector3.UP * 0.92)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _release(v: Vector3, cooldown: float) -> void:
	state = AIR
	_climb_body = null
	velocity = v
	_grab_cd = cooldown


## Something knocked you off (a window, later: debris, birds, residents).
func fling(v: Vector3, why: String) -> void:
	if dead:
		return
	_release(v, 0.9)
	message.emit(why)
	Game.rumble(0.5, 0.7, 0.3)


# ---------------------------------------------------------------- hazards

func _on_touchdown(i: int, pos: Vector3) -> void:
	if dead:
		return
	var d := global_position.distance_to(pos)
	Game.rumble(0.6 / (1.0 + d / 15.0), 1.0 / (1.0 + d / 12.0), 0.35)
	if state == CLIMB and not Game.settings.assist_infinite_grip:
		var li := walker.leg_of(_climb_body)
		if li == i:
			grip -= Game.diff("stomp_cost")
			message.emit("STOMP! Hold on!")
		elif li == -1:
			grip -= Game.diff("stomp_cost") * 0.15
	elif state == GROUND and global_position.y < 0.5 and Vector2(pos.x - global_position.x, pos.z - global_position.z).length() < 7.0:
		velocity.y = 4.0          # the shockwave knocks you off your feet
		state = AIR


## A foot coming down on you is fatal. (Planted feet just block you like walls.)
func _check_squash() -> void:
	if not walker:
		return
	for i in Gait.NLEGS:
		var f := Gait.foot_state(i, walker.t)
		if f.swing < 0.5:
			continue
		var fp: Vector3 = f.pos
		var sole := fp.y - Gait.ANKLE_H
		var flat := Vector2(fp.x - global_position.x, fp.z - global_position.z).length()
		if flat < 2.6 and sole < global_position.y + 1.8 and sole > global_position.y - 0.5:
			die("SQUASHED by a 2,000-tonne foot.")
			return


func die(reason: String) -> void:
	if dead:
		return
	dead = true
	state = AIR
	_climb_body = null
	velocity = Vector3.ZERO
	model.rotation.x = -PI / 2.0
	Game.sfx("splat", global_position, 0.0)
	Game.rumble(0.8, 1.0, 0.4)
	died.emit(reason)
