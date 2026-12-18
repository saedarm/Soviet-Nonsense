extends Node3D
## Title screen: the block walks past behind the menu.

@onready var walker: Walker = $World/Walker
@onready var cam: Camera3D = $Camera3D
@onready var ground_mesh: MeshInstance3D = $World/Ground/Mesh

var _a := 0.0


func _ready() -> void:
	walker.t = 20.0
	var m := Menus.new()
	m.mode = "main"
	add_child(m)
	Game.apply_settings()
	Game.play_music("menu")


func _process(delta: float) -> void:
	_a += delta * 0.05
	var c := Gait.body_transform(walker.t).origin
	cam.global_position = Vector3(c.x - 110.0 * cos(_a), 6.0, 95.0 * sin(_a) + 40.0)
	cam.look_at(Vector3(c.x, 14.0, 0.0))
	ground_mesh.global_position = Vector3(snappedf(c.x, 20.0), 0.0, 0.0)
