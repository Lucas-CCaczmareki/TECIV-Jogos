extends Node2D
class_name WolfAttackQueueMarkers

# Números sobre os alvos da fila de ataques do lobo (menu de comandos), na ordem em que ele
# vai atacar: 1, 2, 3... Cliques seguidos no mesmo alvo viram um grupo ("1 ×3"); o mesmo
# alvo em grupos diferentes mostra os dois números ("1 · 3"). Clique no chão marca o ponto.
# Criado e atualizado pelo WolfCommandController. Desenha em coordenadas globais (top_level).

const COLOR := Color(0.5, 0.93, 1.0) # cor do Vínculo
const OUTLINE := Color(0.02, 0.03, 0.06, 0.9)
const FONT := preload("res://assets/fonts/public_pixel.ttf")
const FONT_SIZE := 32
const HEAD_OFFSET := Vector2(0, -40) # acima da barra de vida (e do losango do Atrair)
const NO_BAR_OFFSET := Vector2(0, -90) # alvo sem barra de vida (alavanca)

## Ordens na sequência, a primeira é a que está em andamento:
## {"has_target": bool, "target": Node2D, "point": Vector2}
var orders: Array[Dictionary] = []

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	top_level = true
	z_index = 20

func set_orders(new_orders: Array[Dictionary]) -> void:
	orders = new_orders
	visible = not orders.is_empty()
	queue_redraw()

func _process(_delta: float) -> void:
	if visible:
		queue_redraw() # os alvos se mexem

func _draw() -> void:
	# junta cliques seguidos no mesmo alvo num grupo e monta o texto de cada posição
	var labels := {} # chave (alvo ou ponto) -> Array[String]
	var anchors := {} # chave -> posição
	var group := 0
	var last_key: Variant = null
	var count := 0
	for order in orders:
		var target: Node2D = order["target"] if order["has_target"] and is_instance_valid(order["target"]) else null
		if order["has_target"] and target == null:
			continue # alvo morreu (vai ser pulado)
		var key: Variant = target if target else order["point"]
		if target and last_key is Node2D and key == last_key:
			count += 1
			labels[key][-1] = "%d ×%d" % [group, count]
			continue
		group += 1
		count = 1
		last_key = key
		if not labels.has(key):
			labels[key] = []
			anchors[key] = _head_of(target) if target else order["point"]
		labels[key].append(str(group))

	for key in labels:
		var text := " · ".join(labels[key])
		var size := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, FONT_SIZE)
		var pos: Vector2 = anchors[key] + Vector2(-size.x / 2.0, 0)
		draw_string_outline(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 10, OUTLINE)
		draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, COLOR)
		if not (key is Node2D):
			draw_arc(anchors[key] + Vector2(0, 18), 10.0, 0.0, TAU, 24, COLOR, 2.0, true) # ponto no chão

func _head_of(target: Node2D) -> Vector2:
	var bar := target.get("health_bar") as Node2D
	if bar:
		return bar.global_position + HEAD_OFFSET
	return target.global_position + NO_BAR_OFFSET
