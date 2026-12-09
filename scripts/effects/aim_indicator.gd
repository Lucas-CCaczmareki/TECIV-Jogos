extends Node2D
class_name WolfAimIndicator

# Mira das skills com alvo (GDD 11 "Restringir inimigos (mira)"): círculo do alcance em volta
# do lobo, linha até o cursor e um anel no alvo válido. Criado e atualizado pelo
# WolfCommandController enquanto a mira está ativa. Desenha em coordenadas globais (top_level).

const VALID_COLOR := Color(0.5, 0.93, 1.0)
const IDLE_COLOR := Color(0.85, 0.85, 0.85, 0.7)
const OUT_COLOR := Color(0.95, 0.45, 0.38, 0.8)

var origin := Vector2.ZERO
var cursor := Vector2.ZERO
var max_range := 0.0
var target: Node2D # alvo válido sob o cursor (null = nenhum)
## false: só o anel no alvo (destaque do que está sob o cursor fora da mira)
var show_line := true
## Mira de destino (Atrair): cursor é o ponto escolhido; area_radius em volta do lobo e os
## afetados destacados
var point_mode := false
var point_valid := false
var area_radius := 0.0
var affected: Array[Node2D] = []

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	top_level = true
	z_index = 20

func update_aim(new_origin: Vector2, new_cursor: Vector2, new_target: Node2D) -> void:
	origin = new_origin
	cursor = new_cursor
	target = new_target
	queue_redraw()

func _draw() -> void:
	if not show_line:
		if is_instance_valid(target):
			draw_arc(target.global_position, 48.0, 0.0, TAU, 48, Color(IDLE_COLOR, 0.9), 3.0, true)
		return
	if point_mode:
		_draw_point_mode()
		return
	if max_range > 0.0:
		draw_arc(origin, max_range, 0.0, TAU, 96, Color(VALID_COLOR, 0.35), 3.0, true)
	var to_cursor := cursor - origin
	var reach := to_cursor.length() if max_range <= 0.0 else minf(to_cursor.length(), max_range)
	var end := origin + to_cursor.normalized() * reach if to_cursor != Vector2.ZERO else origin
	draw_line(origin, end, VALID_COLOR if target else IDLE_COLOR, 3.0, true)
	if end.distance_to(cursor) > 1.0:
		draw_dashed_line(end, cursor, OUT_COLOR, 2.0, 10.0) # passou do alcance
	if is_instance_valid(target):
		var pulse := 1.0 + sin(Time.get_ticks_msec() / 120.0) * 0.08
		draw_arc(target.global_position, 52.0 * pulse, 0.0, TAU, 48, VALID_COLOR, 4.0, true)

func _draw_point_mode() -> void:
	if area_radius > 0.0:
		draw_circle(origin, area_radius, Color(VALID_COLOR, 0.06))
		draw_arc(origin, area_radius, 0.0, TAU, 96, Color(VALID_COLOR, 0.55), 3.0, true)
	for node in affected:
		if is_instance_valid(node):
			draw_arc(node.global_position, 44.0, 0.0, TAU, 40, VALID_COLOR, 3.0, true)
	var color := VALID_COLOR if point_valid else OUT_COLOR
	draw_dashed_line(origin, cursor, color, 2.0, 10.0)
	draw_arc(cursor, 18.0, 0.0, TAU, 32, color, 3.0, true)
	draw_circle(cursor, 5.0, color)
