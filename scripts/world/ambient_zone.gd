extends Area2D
class_name AmbientZone

# Trecho da chunk com luz geral diferente da chunk (ex.: área aberta clara numa chunk escura,
# ou o contrário). Com o jogador dentro, a ChunkManager troca o ambiente com fade; ao sair,
# volta pro da chunk. Desenhe a área com CollisionShape2D filhos.

## Luz geral enquanto o jogador está aqui (branco = claro, sem escurecer)
@export var ambient_color := Color.WHITE
## Tempo da troca (s)
@export_range(0.0, 3.0, 0.05) var fade_time := 0.8

func _ready() -> void:
	monitorable = false
	collision_layer = 0
	collision_mask = 2 # player
	body_entered.connect(func(body: Node2D):
		if body.is_in_group(&"player"):
			Events.ambient_zone_entered.emit(get_instance_id(), ambient_color, fade_time))
	body_exited.connect(func(body: Node2D):
		if body.is_in_group(&"player"):
			Events.ambient_zone_exited.emit(get_instance_id(), fade_time))

func _exit_tree() -> void:
	Events.ambient_zone_exited.emit(get_instance_id(), 0.0)
