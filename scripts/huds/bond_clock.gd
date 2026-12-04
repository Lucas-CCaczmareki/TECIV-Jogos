extends Control
class_name BondClock

# Relógio do menu do lobo: o "tempo" que resta é o Vínculo. A fatia e o ponteiro
# descem no sentido anti-horário conforme o Vínculo é gasto. Desenhado por código.

@export var fill_color := Color(0.2, 0.62, 0.86)
@export var light_color := Color(0.5, 0.93, 1.0)
@export var ring_color := Color(0.45, 0.37, 0.22)
@export var back_color := Color(0.06, 0.05, 0.055, 0.88)

var ratio := 1.0:
	set(value):
		ratio = clampf(value, 0.0, 1.0)
		queue_redraw()

func _draw() -> void:
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 3.0
	draw_circle(center, radius, back_color)

	# fatia do Vínculo restante, a partir do "meio-dia"
	if ratio > 0.0:
		var start := -PI / 2.0
		var end := start + TAU * ratio
		var points := PackedVector2Array([center])
		var steps := maxi(int(48 * ratio), 2)
		for i in steps + 1:
			var angle := lerpf(start, end, float(i) / steps)
			points.append(center + Vector2.from_angle(angle) * (radius - 4.0))
		draw_colored_polygon(points, fill_color)

	# marcas das horas
	for i in 12:
		var dir := Vector2.from_angle(TAU * i / 12.0)
		draw_line(center + dir * (radius - 6.0), center + dir * (radius - 2.0), ring_color, 2.0)

	# ponteiro na borda da fatia
	var hand := Vector2.from_angle(-PI / 2.0 + TAU * ratio)
	draw_line(center, center + hand * (radius - 8.0), light_color, 3.0, true)
	draw_circle(center, 4.0, light_color)
	draw_arc(center, radius, 0.0, TAU, 64, ring_color, 3.0, true)
