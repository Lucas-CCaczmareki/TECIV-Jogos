extends Node2D
class_name ChunkManager

@export var initial_chunk: PackedScene
var _prepared_chunk: Node2D

func prepare_initial_chunk() -> Node2D:
	if initial_chunk == null:
		push_error("ChunkManager '%s' não tem uma chunk inicial configurada." % name)
		return null
	if _prepared_chunk == null:
		_prepared_chunk = initial_chunk.instantiate() as Node2D
	return _prepared_chunk

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var chunk := _prepared_chunk if _prepared_chunk != null else prepare_initial_chunk()
	if chunk == null:
		return
	add_child(chunk)
