extends Control
class_name BossBar

# Barra de vida do boss no rodapé da HUD (TDD 12), com o nome, marcas onde as fases mudam e
# as falas do Rei logo abaixo. Só ouve o Events: aparece em boss_started e some na vitória.
# A parte perdida fica clara por um instante antes de sumir, como a barra dos inimigos.

const FONT := preload("res://assets/fonts/public_pixel.ttf")

@export var bar_width := 620.0
@export var bar_height := 14.0
@export var bottom_margin := 64.0
@export var back_color := Color(0.05, 0.03, 0.06, 0.85)
@export var fill_color := Color(0.55, 0.22, 0.78)
@export var chip_color := Color(0.95, 0.75, 0.45)
@export var border_color := Color(0.95, 0.82, 0.45)
@export var line_time := 2.8 # tempo da fala na tela, sem contar os fades
## Onde desenhar as marcas das fases (frações da vida; mesmo valor do Boss)
@export var phase_marks: Array[float] = [0.66, 0.33]

var _name := ""
var _ratio := 1.0
var _chip := 1.0
var _chip_tween: Tween
var _fade_tween: Tween
var _line_tween: Tween
var _line_label: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	hide()

	_line_label = Label.new()
	_line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line_label.add_theme_font_override("font", FONT)
	_line_label.add_theme_font_size_override("font_size", 12)
	_line_label.add_theme_color_override("font_color", Color(0.85, 0.75, 1.0))
	_line_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_line_label.add_theme_constant_override("outline_size", 6)
	_line_label.modulate.a = 0.0
	add_child(_line_label)
	_line_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_line_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_line_label.offset_top = -bottom_margin + bar_height + 12.0
	_line_label.offset_bottom = _line_label.offset_top

	Events.boss_started.connect(_on_started)
	Events.boss_health_changed.connect(_on_health_changed)
	Events.boss_line.connect(_on_line)
	Events.boss_defeated.connect(_on_defeated)

func _on_started(boss_name: String, _max_health: int) -> void:
	_name = boss_name
	_ratio = 1.0
	_chip = 1.0
	show()
	_fade_to(1.0)
	queue_redraw()

func _on_health_changed(current: int, maximum: int) -> void:
	var new_ratio := clampf(float(current) / maxf(maximum, 1), 0.0, 1.0)
	if new_ratio > _ratio:
		_chip = new_ratio
	_ratio = new_ratio
	if _chip_tween and _chip_tween.is_valid():
		_chip_tween.kill()
	_chip_tween = create_tween()
	_chip_tween.tween_interval(0.35)
	_chip_tween.tween_method(_set_chip, _chip, _ratio, 0.4)
	queue_redraw()

func _set_chip(value: float) -> void:
	_chip = value
	queue_redraw()

func _on_line(text: String) -> void:
	_line_label.text = text
	if _line_tween:
		_line_tween.kill()
	_line_tween = create_tween()
	_line_tween.tween_property(_line_label, "modulate:a", 1.0, 0.25)
	_line_tween.tween_interval(line_time)
	_line_tween.tween_property(_line_label, "modulate:a", 0.0, 0.6)

func _on_defeated() -> void:
	_fade_to(0.0)

func _fade_to(alpha: float) -> void:
	if _fade_tween:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", alpha, 0.6)
	if alpha <= 0.0:
		_fade_tween.tween_callback(hide)

func _bar_rect() -> Rect2:
	return Rect2((size.x - bar_width) / 2.0, size.y - bottom_margin, bar_width, bar_height)

func _draw() -> void:
	var rect := _bar_rect()
	draw_rect(rect.grow(3.0), Color.BLACK)
	draw_rect(rect.grow(2.0), border_color, false, 1.0)
	draw_rect(rect, back_color)
	if _chip > _ratio:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * _chip, rect.size.y)), chip_color)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * _ratio, rect.size.y)), fill_color)
	# brilho no topo, pra não parecer chapado
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * _ratio, 3.0)), fill_color.lightened(0.35))
	for mark in phase_marks:
		var x := rect.position.x + rect.size.x * mark
		draw_line(Vector2(x, rect.position.y - 3.0), Vector2(x, rect.end.y + 3.0), border_color, 2.0)
	if _name != "":
		var font_size := 14
		var text_size := FONT.get_string_size(_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pos := Vector2(size.x / 2.0 - text_size.x / 2.0, rect.position.y - 10.0)
		draw_string_outline(FONT, pos, _name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color.BLACK)
		draw_string(FONT, pos, _name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, border_color)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
