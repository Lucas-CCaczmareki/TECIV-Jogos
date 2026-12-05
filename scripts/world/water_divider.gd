extends Area2D
# divisor invisível entre o lado de fora (esquerda) e o castelo (direita). Esconde a água
# enquanto o jogador está no castelo, pra ela não aparecer atrás das paredes.
# Vale o lado por onde ele SAI da área: entrar e voltar pelo mesmo lado não muda nada

@export var water: CanvasItem
@export var spawn_point: Node2D # sem jogador na cena, define se a chunk começa com a água visível
@export var fade_time := 0.3

var _tween: Tween


func _ready() -> void:
	body_exited.connect(_on_body_exited)
	# o jogador já está posicionado quando a chunk entra (spawn ou checkpoint)
	var start := get_tree().get_first_node_in_group("player") as Node2D
	if start == null:
		start = spawn_point
	if start != null and _is_castle_side(start.global_position):
		water.visible = false
		water.modulate.a = 0.0


# recebe posição global e compara em coordenadas da chunk (pai do divisor)
func _is_castle_side(point: Vector2) -> bool:
	var local := (get_parent() as Node2D).to_local(point)
	# a ala sul do castelo (inclui a sala do boss) avança pra esquerda do divisor
	return local.x > position.x or (local.x > 500.0 and local.y > 1000.0)


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") and body.is_inside_tree():
		_show_water(not _is_castle_side(body.global_position))


func _show_water(show_it: bool) -> void:
	if _tween != null:
		_tween.kill()
	if show_it:
		water.visible = true
	_tween = create_tween()
	_tween.tween_property(water, "modulate:a", 1.0 if show_it else 0.0, fade_time)
	if not show_it:
		_tween.tween_callback(water.hide)
