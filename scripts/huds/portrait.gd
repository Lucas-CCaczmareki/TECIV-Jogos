extends Control
class_name Portrait

# Retrato redondo com moldura e indicador de cooldown (escurece e vai "abrindo" no sentido horário).
# Tudo desenhado por código: não depende de arte de moldura.

@export var texture: Texture2D
@export var ring_color := Color(0.62, 0.5, 0.27)
@export var accent_color := Color(0.95, 0.82, 0.45) # arco de progresso do cooldown
@export var font: Font

var _duration := 0.0
var _left := 0.0

func _ready() -> void:
	set_process(false)

func start_cooldown(duration: float) -> void:
	if duration <= 0.0:
		stop_cooldown()
		return
	_duration = duration
	_left = duration
	set_process(true)
	queue_redraw()

func stop_cooldown() -> void:
	_left = 0.0
	set_process(false)
	queue_redraw()

func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		stop_cooldown()
	else:
		queue_redraw()

func _draw() -> void:
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 4.0

	draw_circle(center, radius, Color(0.07, 0.065, 0.08, 0.95))
	if texture:
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 48:
			var dir := Vector2.from_angle(TAU * i / 48.0)
			points.append(center + dir * radius)
			uvs.append(Vector2(0.5, 0.5) + dir * 0.5)
		draw_colored_polygon(points, Color.WHITE, uvs, texture)

	if _left > 0.0:
		_draw_cooldown(center, radius)

	# moldura: aro escuro, aro dourado e 4 cravos
	draw_arc(center, radius + 1.0, 0.0, TAU, 64, Color(0.05, 0.04, 0.03), 6.0, true)
	draw_arc(center, radius + 1.0, 0.0, TAU, 64, ring_color, 2.5, true)
	for i in 4:
		var p := center + Vector2.from_angle(TAU * i / 4.0) * (radius + 1.0)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), ring_color)

func _draw_cooldown(center: Vector2, radius: float) -> void:
	var remaining := clampf(_left / _duration, 0.0, 1.0)
	var start := -PI / 2.0 + TAU * (1.0 - remaining)
	var end := -PI / 2.0 + TAU
	var sector := PackedVector2Array([center])
	var steps := maxi(2, ceili(48 * remaining))
	for i in steps + 1:
		sector.append(center + Vector2.from_angle(lerpf(start, end, float(i) / steps)) * radius)

	draw_circle(center, radius, Color(0, 0, 0, 0.3))
	if remaining > 0.02: # setor fino demais não triangula
		draw_colored_polygon(sector, Color(0, 0, 0, 0.55))
	draw_arc(center, radius - 3.0, -PI / 2.0, start, 48, accent_color, 3.0, true)

	if font:
		var text := "%.1f" % _left
		var pos := Vector2(0, center.y + 6.0)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, 4, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color.WHITE)
