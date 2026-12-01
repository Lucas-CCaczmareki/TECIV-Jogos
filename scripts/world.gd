extends Node2D

@export var player_scene: PackedScene
@export var chunks_scene: PackedScene

func _ready() -> void:
	var chunk_manager := chunks_scene.instantiate() as ChunkManager
	var initial_chunk := chunk_manager.prepare_initial_chunk()
	if initial_chunk == null:
		return
	var spawn_point := initial_chunk.get_node_or_null("PlayerSpawnPoint") as Marker2D
	if spawn_point == null:
		push_error("A chunk inicial precisa de um PlayerSpawnPoint.")
		return

	var player := player_scene.instantiate() as Node2D
	player.global_position = spawn_point.global_position
	add_child(player)
	add_child(chunk_manager)

	var weapon_manager := player.get_node("WeaponManager") as WeaponManager
	weapon_manager.weapon_changed.connect($HudManager.bind_weapon)
	$HudManager.bind_weapon(weapon_manager.get_weapon())
