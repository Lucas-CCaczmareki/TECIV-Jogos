extends Camera2D

## Tempo da transição quando uma sala pede outro zoom (Events.camera_zoom_requested)
@export var zoom_tween_time := 1.2

var _default_zoom := Vector2.ONE
var _zoom_tween: Tween

func _ready() -> void:
	_default_zoom = zoom
	Events.camera_bounds_changed.connect(_on_bounds_changed)
	Events.camera_zoom_requested.connect(_on_zoom_requested)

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
