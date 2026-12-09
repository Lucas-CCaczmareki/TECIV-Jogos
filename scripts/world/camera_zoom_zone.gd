extends Area2D
class_name CameraZoomZone

# Trecho em que a câmera se afasta (ex.: o corredor da placa, pra ver os espinhos baixando)
# e, com um foco, também puxa o centro na direção dele.
# Com o jogador ou o lobo dentro, pede o zoom (Events.camera_zoom_requested); quando os dois
# saem, volta ao normal. Desenhe a área com CollisionShape2D filhos.

## Zoom enquanto alguém está dentro (menor = mais aberto; o normal é 0.5)
@export_range(0.1, 2.0, 0.01) var zoom := 0.38
## Também conta o lobo (senão só o jogador)
@export var include_companion := true
## Ponto que a câmera também quer mostrar (ex.: um Marker2D nos espinhos). Vazio: só o zoom
@export var focus: Node2D
## Quanto o centro da câmera vai do jogador até o foco (0.5 = meio do caminho)
@export_range(0.0, 1.0, 0.05) var focus_weight := 0.5

var _inside := {} # instance_id -> true

func _ready() -> void:
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	set_collision_mask_value(2, true) # player
	if include_companion:
		set_collision_mask_value(4, true) # companion
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node2D) -> void:
	if not _counts(body):
		return
	if _inside.is_empty():
		Events.camera_zoom_requested.emit(zoom)
		if focus:
			Events.camera_focus_requested.emit(focus.global_position, focus_weight)
	_inside[body.get_instance_id()] = true

func _on_body_exited(body: Node2D) -> void:
	if not _inside.erase(body.get_instance_id()):
		return
	if _inside.is_empty():
		_release()

func _release() -> void:
	Events.camera_zoom_requested.emit(0.0)
	if focus:
		Events.camera_focus_requested.emit(Vector2.ZERO, 0.0)

func _counts(body: Node2D) -> bool:
	return body.is_in_group(&"player") or (include_companion and body.is_in_group(&"companion"))

# a chunk saiu (troca/respawn) com alguém dentro: a câmera não fica presa aberta
func _exit_tree() -> void:
	if not _inside.is_empty():
		_release()
