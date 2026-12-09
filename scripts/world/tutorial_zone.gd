extends Area2D
class_name TutorialZone

# Mostra uma dica de controle (TutorialPopup) quando o jogador entra. Cada dica aparece uma vez
# por partida, então a zona pode ficar no mapa pra sempre (ex.: no PlayerSpawnPoint).

## Qual dica: move, shoot, switch, wolf, item (TutorialPopup.TUTORIALS)
@export var tutorial_id: StringName = &"move"
## Espera depois de entrar (s): no começo da partida a tela ainda está no fade
@export var delay := 1.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 # player
	monitorable = false
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	set_deferred("monitoring", false)
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
	Events.tutorial_requested.emit(tutorial_id)
