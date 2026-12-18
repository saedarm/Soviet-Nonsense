class_name Gait
## The block's walk, ported from Soviet-Nonsense/src/gait.js.
## Everything is a pure function of time t (seconds), so the walk is identical every run.

const T := 6.4          # full leg cycle (s)
const DUTY := 0.70      # fraction of the cycle a foot is planted
const STRIDE := 13.0    # metres the body travels during one stance
const LIFT := 4.6       # max ankle lift during swing (m)
const SPEED := STRIDE / (DUTY * T)   # ~2.9 m/s

# layout (config.js)
const BODY_LEN := 88.0
const RIDE_H := 17.0
const LEG_X: Array[float] = [-33.0, -11.0, 11.0, 33.0]
const HIP_Y := -2.6
const HIP_Z := 9.2
const FOOT_Z := 23.0
const ANKLE_H := 1.9
const THIGH := 12.5
const SHIN := 18.0
const E_TRUN := 2.2     # hip trunnion offset (legs.js)

const NSIDE := 4
const NLEGS := 8


static func _fract(x: float) -> float:
	return x - floorf(x)


## Static info for leg i: 0..3 are the +Z side, 4..7 the -Z side.
static func leg_info(i: int) -> Dictionary:
	var side := 1 if i < NSIDE else -1
	var k := i % NSIDE
	var group := (k + (0 if side > 0 else 1)) % 2   # alternating tetrapod
	var lx: float = LEG_X[k]
	return {
		"side": side,
		"phase": _fract(group * 0.5 + k * 0.035 + (0.0 if side > 0 else 0.02)),
		"hip": Vector3(lx, HIP_Y, side * HIP_Z),     # walker-local
		"home_x": lx + 1.5 + signf(lx) * (5.0 if absf(lx) > 20.0 else 2.2),
		"home_z": side * FOOT_Z,
	}


static var LEGS: Array[Dictionary] = _make_legs()

static func _make_legs() -> Array[Dictionary]:
	var a: Array[Dictionary] = []
	for i in NLEGS:
		a.append(leg_info(i))
	return a


## World-space ankle position and swing info for leg i at time t.
## swing: 0 while planted, 0..1 while in the air. plant_age: seconds since touchdown.
static func foot_state(i: int, t: float) -> Dictionary:
	var L := LEGS[i]
	var u := _fract(t / T + L.phase)
	var rx := 0.0
	var y := 0.0
	var swing := 0.0
	var pitch := 0.0
	if u < DUTY:
		rx = STRIDE * (0.5 - u / DUTY)
	else:
		var s := (u - DUTY) / (1.0 - DUTY)
		swing = s
		var e := s * s * (3.0 - 2.0 * s)          # slow peel-off, fast middle, slow before the slam
		rx = STRIDE * (-0.5 + e)
		var up := minf(1.0, s / 0.38)
		var dn := maxf(0.0, (s - 0.62) / 0.38)
		y = maxf(0.0, LIFT * ((1.0 - (1.0 - up) * (1.0 - up)) - dn * dn * dn))
		pitch = sin(PI * minf(1.0, s * 1.5)) * 0.22 - dn * 0.10
	return {
		"pos": Vector3(SPEED * t + L.home_x + rx, ANKLE_H + y, L.home_z),
		"swing": swing,
		"pitch": pitch,
		"plant_age": u * T,
	}


## The building's world transform at time t (bob, surge, sway).
static func body_transform(t: float) -> Transform3D:
	var ph2 := 2.0 * t / T
	var y := RIDE_H - 0.34 * cos(TAU * (ph2 - 0.13))
	var age := _fract(ph2) * (T / 2.0)
	y += 0.07 * exp(-age * 2.6) * sin(age * 15.0)       # shudder after each touchdown
	var x := SPEED * t + 0.35 * sin(TAU * (ph2 - 0.3))
	var z := 0.28 * sin(TAU * (t / T) + 0.4)
	var roll := 0.013 * sin(TAU * (t / T) - 0.5) + 0.004 * exp(-age * 2.0) * sin(age * 11.0)
	var pitch := 0.006 * sin(TAU * ph2 + 1.0)
	var yaw := 0.004 * sin(TAU * (t / T) + 2.0)
	# three.js Euler(roll, yaw, pitch) in XYZ order
	var b := Basis.from_euler(Vector3(roll, yaw, pitch), EULER_ORDER_XYZ)
	return Transform3D(b, Vector3(x, y, z))


## Camera shake (metres) from recent footfalls near point p.
static func shake(t: float, p: Vector3) -> Vector3:
	var sx := 0.0
	var sy := 0.0
	for i in NLEGS:
		var f := foot_state(i, t)
		var a: float = f.plant_age
		if a > 2.5:
			continue
		var fp: Vector3 = f.pos
		var d := Vector2(fp.x - p.x, fp.z - p.z).length()
		var amp := 0.16 / (1.0 + d / 14.0) * exp(-a * 2.8)
		sy += amp * sin(a * 34.0 + i)
		sx += amp * 0.5 * sin(a * 27.0 + i * 2.1)
	return Vector3(sx, sy, sx * 0.6)


## Two-bone IK: knee position for a hip and foot, bending toward pole.
static func solve_knee(hip: Vector3, foot: Vector3, pole: Vector3, l1: float, l2: float) -> Vector3:
	var axis := foot - hip
	var d := axis.length()
	var dc := clampf(d, absf(l1 - l2) * 1.001 + 0.001, (l1 + l2) * 0.999)
	axis /= d
	var a := (l1 * l1 - l2 * l2 + dc * dc) / (2.0 * dc)
	var h := sqrt(maxf(0.0, l1 * l1 - a * a))
	var perp := (pole - axis * pole.dot(axis)).normalized()
	return hip + axis * a + perp * h
