extends Camera2D

## Tempo da transição quando uma sala pede outro zoom (Events.camera_zoom_requested)
@export var zoom_tween_time := 1.2

## Velocidade com que o centro vai até o foco pedido (Events.camera_focus_requested) e volta
@export var focus_speed := 2.5

var _default_zoom := Vector2.ONE
var _zoom_tween: Tween
var _focus_point := Vector2.ZERO
var _focus_weight := 0.0

func _ready() -> void:
	_default_zoom = zoom
	Events.camera_bounds_changed.connect(_on_bounds_changed)
	Events.camera_zoom_requested.connect(_on_zoom_requested)
	Events.camera_focus_requested.connect(_on_focus_requested)

func _on_bounds_changed(b: Rect2) -> void:
	limit_left = int(b.position.x)
	limit_top = int(b.position.y)
	limit_right = int(b.end.x)
	limit_bottom = int(b.end.y)

func _on_zoom_requested(z: float) -> void:
	var target := _default_zoom if z <= 0.0 else Vector2(z, z)
	if _zoom_tween:
		_zoom_tween.kill()
	_zoom_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_zoom_tween.tween_property(self, "zoom", target, zoom_tween_time)

func _on_focus_requested(point: Vector2, weight: float) -> void:
	_focus_point = point
	_focus_weight = clampf(weight, 0.0, 1.0)

# o centro desliza até o ponto entre o jogador e o foco (offset), e volta quando o foco solta
func _process(delta: float) -> void:
	var target := Vector2.ZERO
	if _focus_weight > 0.0:
		target = (_focus_point - get_parent().global_position) * _focus_weight
	offset = offset.lerp(target, clampf(focus_speed * delta, 0.0, 1.0))
