extends Control
class_name AmmoHUD

# HUD da arma (canto inferior direito), no estilo Enter the Gungeon:
# moldura com o sprite da arma, contador embaixo e uma coluna de balas à direita.
# A coluna também mostra a recarga enchendo de baixo pra cima.

@export var column_max_height := 220.0
@export var pip_width := 14.0
@export var loaded_color := Color(0.98, 0.86, 0.45)
@export var spent_color := Color(0.22, 0.2, 0.19, 0.85)
@export var outline_color := Color(0.03, 0.02, 0.02)

@onready var frame: PanelContainer = $Frame
@onready var weapon_img: TextureRect = $Frame/WeaponImg
@onready var ammo_label: Label = $AmmoLabel

var _weapon: Weapon
var _ammo := 0
var _capacity := 0
var _reload_total := 0.0
var _reload_left := 0.0

func _ready() -> void:
	set_process(false)

func bind_weapon(w: Weapon) -> void:
	# desliga a arma anterior antes de ligar a nova
	if is_instance_valid(_weapon) and _weapon is RangedWeapon:
		_weapon.ammo_changed.disconnect(_update_ammo)
		_weapon.reload_started.disconnect(_on_reload_started)
		_weapon.reload_finished.disconnect(_stop_reload)
		_weapon.reload_cancelled.disconnect(_stop_reload)
	_weapon = w
	_stop_reload()

	visible = w != null
	if w == null:
		return

	var sprite := w.get_node_or_null("Sprite2D") as Sprite2D
	weapon_img.texture = sprite.texture if sprite else null

	if w is RangedWeapon:
		w.ammo_changed.connect(_update_ammo)
		w.reload_started.connect(_on_reload_started)
		w.reload_finished.connect(_stop_reload)
		w.reload_cancelled.connect(_stop_reload)
		_update_ammo(w.ammo, w.get_capacity())
	else:
		_capacity = 0 # corpo a corpo: sem munição
		ammo_label.text = ""
		queue_redraw()

func _update_ammo(current: int, maximum: int) -> void:
	_ammo = current
	_capacity = maximum
	ammo_label.text = "%d/%d" % [current, maximum]
	queue_redraw()

func _on_reload_started(duration: float) -> void:
	_reload_total = maxf(duration, 0.01)
	_reload_left = _reload_total
	set_process(true)

func _stop_reload() -> void:
	_reload_left = 0.0
	set_process(false)
	queue_redraw()

func _process(delta: float) -> void:
	_reload_left -= delta
	if _reload_left <= 0.0:
		_stop_reload()
	queue_redraw()

func _draw() -> void:
	if _capacity <= 0:
		return

	var gap := 2.0 if _capacity <= 30 else 1.0
	var pip_h := clampf((column_max_height - gap * (_capacity - 1)) / _capacity, 1.0, 6.0)
	var x := frame.position.x + frame.size.x + 12.0
	var bottom := frame.position.y + frame.size.y

	# na recarga a coluna enche de baixo pra cima
	var loaded := _ammo
	if _reload_left > 0.0:
		loaded = floori(_capacity * (1.0 - _reload_left / _reload_total))

	var top := bottom
	for i in _capacity:
		var rect := Rect2(x, bottom - (i + 1) * pip_h - i * gap, pip_width, pip_h)
		draw_rect(rect.grow(1.0), outline_color)
		if i < loaded:
			draw_rect(rect, loaded_color)
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, minf(1.0, rect.size.y))), loaded_color.lightened(0.4))
		else:
			draw_rect(rect, spent_color)
		top = rect.position.y

	# seta no topo da coluna
	var cx := x + pip_width / 2.0
	var arrow := PackedVector2Array([Vector2(cx, top - 12), Vector2(cx + 6, top - 5), Vector2(cx - 6, top - 5)])
	draw_colored_polygon(arrow, Color(0.85, 0.82, 0.75))
