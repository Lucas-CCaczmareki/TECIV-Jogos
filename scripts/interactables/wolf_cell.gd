@tool
extends Node2D
class_name WolfCell

# Cela do lobo (Chunk1): grades (placeholder desenhado, com colisão) em volta de um retângulo,
# com uma porta de grade (Door, filha) trancada. A chunk abre com open_cell() quando o lobo se alia.
# As paredes da sala fecham os lados que já são parede: aqui só os lados com grade.
# Coordenadas locais da chunk (16 = um tile).

## Retângulo interno da cela (local)
@export var cell_rect := Rect2(0, 0, 72, 120):
	set(value):
		cell_rect = value
		queue_redraw()
## Lados com grade: esquerda, cima, direita, baixo
@export var sides: Array[bool] = [false, false, true, true]:
	set(value):
		sides = value
		queue_redraw()
## Espaço da porta no lado de baixo (x local, relativo ao retângulo; largura)
@export var gate_x := 36.0
@export var gate_width := 32.0
@export var bar_spacing := 5.0
@export var bar_color := Color(0.18, 0.2, 0.27)
@export var bar_highlight := Color(0.42, 0.48, 0.62)
@export var thickness := 4.0

@onready var gate: Door = get_node_or_null("Gate")

func _ready() -> void:
	queue_redraw()
	if Engine.is_editor_hint():
		return
	_build_collision()
	if gate:
		gate.monitoring = false # só abre por código: sem "Abrir"/"trancada" brigando com o "Conversar" do lobo

## Abre a porta da cela (o lobo se aliou ou já tinha se aliado)
func open_cell(animate := true) -> void:
	if gate == null:
		return
	gate.unlock()
	if animate:
		gate.open()
	else:
		gate.start_open = true
		gate._apply_state(true, false)

func _segments() -> Array:
	var r := cell_rect
	var a := r.position
	var b := Vector2(r.end.x, r.position.y)
	var c := r.end
	var d := Vector2(r.position.x, r.end.y)
	var result := []
	if sides[0]: result.append([d, a])
	if sides[1]: result.append([a, b])
	if sides[2]: result.append([b, c])
	if sides[3]:
		# o vão da porta fica sem grade (a Door tem a dela)
		var gx := r.position.x + gate_x
		result.append([d, Vector2(gx - gate_width / 2.0, d.y)])
		result.append([Vector2(gx + gate_width / 2.0, d.y), c])
	return result

func _build_collision() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1 # world
	add_child(body)
	for seg in _segments():
		var from: Vector2 = seg[0]
		var to: Vector2 = seg[1]
		var shape := RectangleShape2D.new()
		shape.size = Vector2(from.distance_to(to) + thickness, thickness)
		var col := CollisionShape2D.new()
		col.shape = shape
		col.position = (from + to) / 2.0
		col.rotation = (to - from).angle()
		body.add_child(col)

func _draw() -> void:
	for seg in _segments():
		var from: Vector2 = seg[0]
		var to: Vector2 = seg[1]
		var length := from.distance_to(to)
		var dir := from.direction_to(to)
		var vertical := absf(dir.y) > absf(dir.x)
		if vertical:
			# grade vista de lado: trilho grosso
			draw_line(from, to, bar_color, thickness)
			draw_line(from + Vector2(-1, 0), to + Vector2(-1, 0), bar_highlight, 1.0)
			continue
		# grade de frente: barras verticais de 20 de altura e dois trilhos
		var height := 20.0
		var count := int(length / bar_spacing)
		for i in count + 1:
			var x := from + dir * minf(i * bar_spacing, length)
			draw_line(x, x + Vector2(0, -height), bar_color, 2.0)
			draw_line(x + Vector2(-0.5, 0), x + Vector2(-0.5, -height), bar_highlight, 0.6)
		for y in [-height, -height * 0.45, 0.0]:
			draw_line(from + Vector2(0, y), to + Vector2(0, y), bar_color, 2.0)
