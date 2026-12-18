extends Node
## Phase 1 behaviour checks. Run: godot --headless --path . --fixed-fps 60 res://tests/phase1_test.tscn
var main: Node3D
var walker
var player
var msgs: Array[String] = []
var deaths: Array[String] = []

func _ready() -> void:
	var game = Game
	game.new_game()
	game.set_setting("difficulty", "normal")
	game.set_setting("assist_infinite_grip", false)
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n: await get_tree().physics_frame

func face(target: Vector3) -> void:
	var d: Vector3 = target - player.global_position
	player.yaw = atan2(-d.x, -d.z)

func local_to_world(l: Vector3) -> Vector3:
	return walker.body.global_transform * l

func _run() -> void:
	var game = Game
	await frames(2)
	walker = main.get_node("World/Walker")
	player = main.get_node("Player")
	player.message.connect(func(m): msgs.append(m))
	player.died.connect(func(r): deaths.append(r))
	await frames(10)
	# facade census
	var climb := 0; var wins := 0; var cps := 0
	for n in walker.body.get_children():
		if n is CollisionShape3D and n.is_in_group("climbable"): climb += 1
		if n is WindowHazard: wins += 1
		if n is Checkpoint: cps += 1
	print("0 facade: climbable shapes %d, window hazards %d, checkpoints %d" % [climb, wins, cps])

	# 1) leg: land on a planted foot, walk into the shin, climb
	var tl: float = walker.t
	while Gait.foot_state(3, tl).swing > 0.0: tl += 0.01
	await frames(int((tl - walker.t) * 60.0) + 5)
	var fp: Vector3 = Gait.foot_state(3, walker.t).pos
	player.respawn(Vector3(fp.x + 2.0, fp.y - Gait.ANKLE_H + 1.6, fp.z))
	await frames(20)
	face(fp)
	Input.action_press("move_forward")
	var grabbed := false
	for i in 120:
		await get_tree().physics_frame
		face(Gait.foot_state(3, walker.t).pos)
		if player.state == Player.CLIMB: grabbed = true; break
	print("1 on foot y=%.2f -> grabbed shin: %s" % [player.global_position.y, grabbed])
	var peak := 0.0; var grip_min := 100.0
	msgs.clear()
	var on_knee := false
	for i in 60 * 14:
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
		grip_min = minf(grip_min, player.grip)
		if player.state == Player.GROUND and player.global_position.y > 10.0: on_knee = true; break
		if player.state == Player.AIR and player.global_position.y < 3.0: break
	Input.action_release("move_forward")
	print("  climbed shin: on knee cap %s at %.1f m, min grip %.0f, msgs %s" % [on_knee, player.global_position.y, grip_min, msgs])
	await frames(60)
	print("  resting on knee: grip %.0f" % player.grip)
	# walk down the thigh toward the hip, then jump for the chassis
	var thigh: Node3D = walker.legs[3].thigh
	Input.action_press("move_forward")
	var reached_hip := false
	for i in 60 * 8:
		face(thigh.global_position)
		await get_tree().physics_frame
		var flat := Vector2(thigh.global_position.x - player.global_position.x, thigh.global_position.z - player.global_position.z).length()
		if flat < 2.2: reached_hip = true; break
		if player.global_position.y < 4.0: break
	print("  walked down thigh: reached hip %s, y %.1f, state %s" % [reached_hip, player.global_position.y, ["GROUND","AIR","CLIMB"][player.state]])
	player.yaw = 0.0
	Input.action_press("jump"); await get_tree().physics_frame; Input.action_release("jump")
	var cp_leg := false
	for i in 60 * 8:
		await get_tree().physics_frame
		if Game.save.checkpoint >= 1: cp_leg = true; break
		if player.dead: break
		if i % 30 == 0:
			var lp: Vector3 = walker.body.global_transform.affine_inverse() * player.global_position
			var what := "-"
			if player.state == Player.CLIMB:
				var li: int = walker.leg_of(player._climb_body)
				what = ("leg %d" % li) if li >= 0 else "block"
				what += " n=%s" % (player._anchor_normal() as Vector3).snapped(Vector3.ONE * 0.01)
			print("    hip-jump %.1fs state %d local (%.1f, %.1f, %.1f) %s grip %.0f" % [i / 60.0, player.state, lp.x, lp.y, lp.z, what, player.grip])
	Input.action_release("move_forward")
	var lq: Vector3 = walker.body.global_transform.affine_inverse() * player.global_position
	print("  hip -> block -> walkway checkpoint: %s (state %s, dead %s, local %.1f %.1f %.1f)" % [cp_leg, ["GROUND","AIR","CLIMB"][player.state], player.dead, lq.x, lq.y, lq.z])
	Game.save.checkpoint = 0

	# 2) chassis side -> walkway checkpoint
	player.respawn(local_to_world(Vector3(5.0, -2.5, 9.6)))
	player.yaw = 0.0   # forward = -Z, toward the chassis on the +Z side
	Input.action_press("move_forward")
	var cp1 := false
	for i in 60 * 6:
		await get_tree().physics_frame
		if game.save.checkpoint >= 1: cp1 = true; break
	Input.action_release("move_forward")
	await frames(30)
	var l: Vector3 = walker.body.global_transform.affine_inverse() * player.global_position
	print("2 chassis climb -> walkway checkpoint %s, local pos (%.1f, %.1f, %.1f), state %s" % [cp1, l.x, l.y, l.z, ["GROUND","AIR","CLIMB"][player.state]])

	# 3) pipe at x=0 from the walkway to the roof (lunge over gaps if stuck)
	# pick a drainpipe on the +Z side with no missing sections
	var px := 0.0
	for n in walker.body.get_children():
		if n is CollisionShape3D and n.is_in_group("climbable") and n.shape is BoxShape3D:
			var sz: Vector3 = n.shape.size
			if sz.x < 0.5 and sz.y > Facade.TOP - Facade.BASE - 0.1 and n.position.z > 0.0:
				px = n.position.x
	print("  full pipe at x %.1f" % px)
	player.respawn(local_to_world(Vector3(px, 0.2, 8.4)))
	await frames(20)
	player.yaw = 0.0
	Input.action_press("move_forward")
	var top := 0.0; var won := false; var lunges := 0; var last_y := -99.0; var still := 0
	for i in 60 * 30:
		await get_tree().physics_frame
		var ly: float = (walker.body.global_transform.affine_inverse() * player.global_position).y
		top = maxf(top, ly)
		if game.save.checkpoint >= 3: won = true; break
		if player.state == Player.CLIMB:
			still = still + 1 if absf(ly - last_y) < 0.001 else 0
			last_y = ly
			if still == 30:
				print("    pipe blocked at local y %.1f, local x %.2f z %.2f" % [ly, (walker.body.global_transform.affine_inverse() * player._anchor()).x, (walker.body.global_transform.affine_inverse() * player._anchor()).z])
			if still > 30 and player.grip > 20.0:   # blocked by a gap: lunge up
				Input.action_press("jump"); await get_tree().physics_frame; Input.action_release("jump"); lunges += 1; still = 0
		if player.state == Player.GROUND and ly > 1.0 and not won:
			pass
	Input.action_release("move_forward")
	print("3 pipe climb: top local y %.1f (roof is %.1f), reached roof %s, lunges %d, grip %.0f, deaths %s" % [top, Facade.TOP, won, lunges, player.grip, deaths])

	# 4) window fling
	var w: WindowHazard = null
	for n in walker.body.get_children():
		if n is WindowHazard: w = n; break
	game.save.checkpoint = 1
	var flung := false
	msgs.clear()
	for i in 60 * 14:
		player.respawn(w.global_transform * Vector3(0.9, -0.4, w.side * 0.7))
		player.state = Player.CLIMB if false else Player.AIR
		await get_tree().physics_frame
		if msgs.size() > 0 and "window" in msgs[0]: flung = true; break
	print("4 window fling: %s, velocity %.1f m/s" % [flung, player.velocity.length()])

	# 5) respawn at checkpoint after death
	deaths.clear()
	player.die("test")
	await get_tree().create_timer(2.3).timeout
	await frames(5)
	l = walker.body.global_transform.affine_inverse() * player.global_position
	print("5 respawned at checkpoint %d: local (%.1f, %.1f, %.1f) dead=%s" % [game.save.checkpoint, l.x, l.y, l.z, player.dead])

	# 6) settings
	game.set_setting("difficulty", "easy")
	print("6 easy -> walker time_scale %.2f, stomp cost %.0f" % [walker.time_scale, game.diff("stomp_cost")])
	var ev := InputEventKey.new(); ev.physical_keycode = KEY_J
	game.rebind("jump", ev)
	print("  rebind jump -> %s" % game.binding_text("jump"))
	game.reset_keys()
	print("  reset -> %s" % game.binding_text("jump"))
	game.set_setting("difficulty", "normal")
	var m := Menus.new(); m.mode = "main"; get_tree().root.add_child(m)
	await frames(2)
	m._show_page(m._build_settings())
	await frames(2)
	print("7 menus built OK")
	get_tree().quit()
