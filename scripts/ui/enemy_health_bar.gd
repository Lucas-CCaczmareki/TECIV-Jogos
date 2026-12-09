extends Node2D
class_name EnemyHealthBar

# Barra de vida discreta sobre o inimigo. Fica fina, some com a vida cheia e tem a
# largura da Hurtbox do dono: como é filha dele, acompanha o tamanho (ex: gerações do Slime).
# A parte perdida fica clara por um instante antes de sumir (estilo Souls).

@export var thickness := 1.2 # em unidades locais do inimigo
@export_range(0.2, 2.0) var width_ratio := 0.9 # relativo à largura da Hurtbox
@export var gap := 3.0 # distância até o topo da Hurtbox
@export var hide_when_full := true
@export var back_color := Color(0.05, 0.03, 0.03, 0.75)
@export var fill_color := Color(0.72, 0.1, 0.08)
@export var chip_color := Color(0.95, 0.75, 0.45)

var _width := 16.0
var _ratio := 1.0
var _chip := 1.0
var _chip_tween: Tween

func _ready() -> void:
	Lighting.unshaded_tree(self) # visível no escuro

func setup(component: HealthComponent) -> void:
	_fit_to_owner()
	component.health_changed.connect(_on_health_changed)
	_on_health_changed(component.health, component.max_health)

# pega a largura e o topo da Hurtbox do dono (se não tiver, mantém a posição da cena)
func _fit_to_owner() -> void:
	var hurtbox := get_parent().get_node_or_null("Hurtbox") as Node2D
	if hurtbox == null:
		return
	for child in hurtbox.get_children():
		var shape_node := child as CollisionShape2D
		if shape_node == null or shape_node.shape == null:
			continue
		var rect := shape_node.shape.get_rect()
		var xf := hurtbox.transform * shape_node.transform
		var top_left := xf * rect.position
		var bottom_right := xf * rect.end
		_width = absf(bottom_right.x - top_left.x) * width_ratio
		var center_x := (top_left.x + bottom_right.x) / 2.0
		position = Vector2(center_x - _width / 2.0, minf(top_left.y, bottom_right.y) - gap - thickness)
		return

func _on_health_changed(current: int, maximum: int) -> void:
	var new_ratio := clampf(float(current) / maxf(maximum, 1), 0.0, 1.0)
	if new_ratio > _ratio:
		_chip = new_ratio # cura: sem rastro
	_ratio = new_ratio
	visible = not (hide_when_full and _ratio >= 1.0)

	if _chip_tween and _chip_tween.is_valid():
		_chip_tween.kill()
	_chip_tween = create_tween()
	_chip_tween.tween_interval(0.35)
	_chip_tween.tween_method(_set_chip, _chip, _ratio, 0.3)
	queue_redraw()

func _set_chip(value: float) -> void:
	_chip = value
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2(-0.4, -0.4), Vector2(_width + 0.8, thickness + 0.8)), back_color)
	draw_rect(Rect2(0, 0, _width * _chip, thickness), chip_color)
	draw_rect(Rect2(0, 0, _width * _ratio, thickness), fill_color)
