class_name Facade
## Builds the climbable facade onto the block body: windows, balconies, drainpipes, a service ledge,
## window hazards and checkpoints. Seeded, so the same seed always gives the same building.
## Rules players learn: ORANGE = grab it, grey concrete = can't, balcony slabs = rest your grip.

const BASE := 0.7            # top of the plinth (walker-local y)
const FLOOR_H := 3.0
const FLOORS := 6
const TOP := BASE + FLOOR_H * FLOORS     # the roof, 18.7
const WALL_Z := 7.7          # facade planes at z = +/-WALL_Z
const HALF := 44.0
const BAY := 4.0
const BAYS := 22
const PIPE_BAYS: Array[int] = [2, 7, 11, 15, 20]   # drainpipes sit on these bay boundaries
const LANDING_BAY := 10       # guaranteed balcony with a checkpoint
const LANDING_FLOOR := 3

const GLASS := Color(0.08, 0.09, 0.1)
const LIT := Color(1.0, 0.72, 0.38)


static func build(body: Node3D, seed: int) -> void:
	for side in [1, -1]:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed * 7 + side + 1
		var z: float = side * WALL_Z
		for b in BAYS:
			var x := -HALF + BAY * (b + 0.5)
			for f in FLOORS:
				var y0 := BASE + FLOOR_H * f
				var landing := b == LANDING_BAY and f == LANDING_FLOOR
				if f >= 1 and (landing or rng.randf() < 0.3):
					_balcony(body, x, y0, side, landing)
				elif f >= 1 and rng.randf() < 0.14:
					var w := WindowHazard.new()
					w.setup(side, rng.randf())
					body.add_child(w)
					w.position = Vector3(x, y0 + 1.6, z + side * 0.06)
				else:
					_window(body, x, y0 + 1.6, side, rng.randf() < 0.35)
		# drainpipes, one 3 m section per floor; some sections are missing (find another way)
		for b in PIPE_BAYS:
			var x := -HALF + BAY * b
			var run_start := 0
			for f in FLOORS + 1:
				var broken := f == FLOORS or (f >= 1 and rng.randf() < 0.18)
				if broken:
					if f > run_start:   # one continuous piece per unbroken run
						var y0 := BASE + FLOOR_H * run_start
						var y1 := BASE + FLOOR_H * f
						Walker.box(body, Vector3(0.3, y1 - y0, 0.3), Vector3(x, (y0 + y1) * 0.5, z + side * 0.2), Walker.ORANGE, true)
					run_start = f + 1
		# a service ledge along the whole floor-2 line: the sideways route between pipes
		Walker.box(body, Vector3(HALF * 2.0, 0.25, 0.45), Vector3(0.0, BASE + FLOOR_H * 2.0, z + side * 0.22), Walker.ORANGE, true)
		# checkpoint 1: the walkway on top of the chassis, either side
		var cp := Checkpoint.new()
		# (tall enough to also cover the first-floor balconies just above it)
		cp.setup(1, "The walkway", Vector3(HALF * 2.0, 5.0, 2.8))
		body.add_child(cp)
		cp.position = Vector3(0.0, 2.5, side * (WALL_Z + 1.4))
	# checkpoint 3: the roof
	var roof := Checkpoint.new()
	roof.setup(3, "The roof", Vector3(HALF * 2.0, 2.0, WALL_Z * 2.0))
	body.add_child(roof)
	roof.position = Vector3(0.0, TOP + 1.0, 0.0)


static func _window(body: Node3D, x: float, y: float, side: int, lit: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 1.6, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = LIT if lit else GLASS
	if lit:
		m.emission_enabled = true
		m.emission = LIT
		m.emission_energy_multiplier = 0.6
	bm.material = m
	mi.mesh = bm
	mi.position = Vector3(x, y, side * (WALL_Z + 0.03))
	body.add_child(mi)


## Slab you can stand on (grip comes back), orange rail you can grab from below.
static func _balcony(body: Node3D, x: float, y0: float, side: int, landing: bool) -> void:
	var z := side * WALL_Z
	Walker.box(body, Vector3(3.6, 0.2, 1.3), Vector3(x, y0 - 0.1, z + side * 0.65), Walker.CONCRETE)
	Walker.box(body, Vector3(3.6, 1.0, 0.08), Vector3(x, y0 + 0.5, z + side * 1.26), Walker.ORANGE, true)
	for sx in [-1.76, 1.76]:
		Walker.box(body, Vector3(0.08, 1.0, 1.3), Vector3(x + sx, y0 + 0.5, z + side * 0.65), Walker.ORANGE, true)
	_window(body, x, y0 + 1.6, side, true)
	if landing:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.25, 0.15)
		lamp.light_energy = 2.0
		lamp.omni_range = 6.0
		lamp.position = Vector3(x, y0 + 2.6, z + side * 0.4)
		body.add_child(lamp)
		Walker.box(body, Vector3(0.6, 0.6, 0.1), Vector3(x, y0 + 2.6, z + side * 0.06), Color(0.8, 0.1, 0.08), false, false)
		var cp := Checkpoint.new()
		cp.setup(2, "The landing, floor 4", Vector3(3.4, 2.0, 1.2))
		body.add_child(cp)
		cp.position = Vector3(x, y0 + 1.0, z + side * 0.65)
