extends Node
## Renders a few screenshots to user://shots/. Needs a display: xvfb-run godot --path . res://tests/shots.tscn
var main; var walker; var player

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_jpg("user://shots/%s.jpg" % name, 0.85)
	print("shot ", name)

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _ready() -> void:
	Game.new_game()
	_run.call_deferred()

func _run() -> void:
	# title
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	get_tree().root.add_child(menu)
	await frames(40)
	await snap("1_title")
	menu.queue_free()
	await frames(2)
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await frames(5)
	walker = main.get_node("World/Walker"); player = main.get_node("Player")
	# stomp warning: stand in the field near where leg 2 will land, mid-descent
	var t: float = walker.t
	while Gait.foot_state(2, t).swing < 0.72: t += 0.01
	var land: Vector3 = Gait.foot_state(2, t).pos
	var tl := t
	while Gait.foot_state(2, tl).swing > 0.0: tl += 0.01
	land = Gait.foot_state(2, tl).pos
	walker.t = t - 0.02
	player.respawn(Vector3(land.x + 9.0, 0.1, land.z + 9.0))
	player.yaw = atan2(9.0, 9.0) ; player.pitch = -0.45
	await frames(2)
	await snap("2_stomp_warning")
	# facade climb with HUD
	Game.save.checkpoint = 1
	var bt: Transform3D = walker.body.global_transform
	player.respawn(bt * Vector3(-36.0, 0.2, 8.4))
	player.yaw = 0.0
	await frames(10)
	Input.action_press("move_forward")
	await frames(150)
	Input.action_release("move_forward")
	print("  climb state ", player.state, " local ", walker.body.global_transform.affine_inverse() * player.global_position)
	player.yaw = 0.35; player.pitch = -0.05
	player.get_node("CamPivot/SpringArm3D").spring_length = 16.0
	await frames(3)
	await snap("3_facade_climb")
	player.get_node("CamPivot/SpringArm3D").spring_length = 7.0
	# knee cap view
	var shin: Node3D = walker.legs[1].shin
	player.respawn(shin.global_transform * Vector3(0.0, 0.6, 0.0))
	player.yaw = -2.2; player.pitch = -0.35
	await frames(20)
	await snap("4_knee_cap")
	# settings menu
	get_tree().paused = true
	main.menus.show_menu()
	main.menus._show_page(main.menus._build_settings())
	await frames(5)
	await snap("5_settings")
	get_tree().quit()
