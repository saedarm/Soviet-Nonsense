class_name Checkpoint
extends Area3D
## Stand in it and your progress is saved here. It only counts while you're standing (not hanging),
## so a respawn always puts you on solid footing. Lives on the moving block, so the saved spot is
## stored in block-local space and respawning puts you back on the same ledge wherever the block is.

var index := 1
var title := ""


func setup(i: int, text: String, size: Vector3) -> void:
	index = i
	title = text
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	add_child(cs)


func _physics_process(_delta: float) -> void:
	if index <= Game.save.checkpoint:
		return
	for b in get_overlapping_bodies():
		if b is Player and not b.dead and b.state == Player.GROUND:
			b.checkpoint_reached.emit(self)
