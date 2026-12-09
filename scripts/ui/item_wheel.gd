extends Control
class_name ItemWheel

# Roda de itens (segurar o E): os SLOT_COUNT itens equipados em volta do centro da tela, um em cada
# direção (cima, direita, baixo, esquerda = slots 1 a 4). A direção do mouse destaca um; soltar o E
# (Inventory.wheel_closed com confirm) ou clicar põe o destacado como ativo. O mouse no centro
# não muda nada. Criada pelo HudManager; só escuta o Inventory e chama set_active/close_wheel.

const FONT := preload("res://assets/fonts/public_pixel.ttf")
const GOLD := Color(0.95, 0.82, 0.45)
const SECTOR_COLOR := Color(0.06, 0.05, 0.05, 0.82)
const HOVER_COLOR := Color(0.32, 0.26, 0.14, 0.92)
const EMPTY_TEXT := Color(0.5, 0.5, 0.5)

## Raio de fora e de dentro da roda (px da tela)
@export var outer_radius := 170.0
@export var inner_radius := 58.0
## Distância do centro até o mouse começar a destacar um slot
@export var dead_zone := 36.0

var hovered := -1
var _inventory: Inventory
var _names: Array[Label] = []
var _center_title: Label
var _center_text: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	for i in Inventory.SLOT_COUNT:
		var label := _make_label(11)
		_names.append(label)
	_center_title = _make_label(11)
	_center_text = _make_label(8)
	_center_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_center_text.modulate = Color(0.85, 0.82, 0.75)

func bind(inventory: Inventory) -> void:
	_inventory = inventory
	if _inventory == null:
		return
	_inventory.wheel_opened.connect(_open)
	_inventory.wheel_closed.connect(_close)
	_inventory.tree_exiting.connect(func(): _inventory = null; hide())

func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func _open() -> void:
	hovered = -1
	show()
	_update()

func _close(confirm: bool) -> void:
	if confirm and _inventory and hovered >= 0:
		_inventory.set_active(hovered)
	hide()

# clique esquerdo também escolhe (e fecha)
func _input(event: InputEvent) -> void:
	if not visible or _inventory == null:
		return
	var button := event as InputEventMouseButton
	if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if hovered >= 0:
			_inventory.set_active(hovered)
		_inventory.close_wheel(false)

func _process(_delta: float) -> void:
	if visible:
		_update()

# centro da tela (não do Control: dentro do CanvasLayer ele pode ainda não ter tamanho)
func _center() -> Vector2:
	return get_viewport_rect().size / 2.0

# slot i fica na direção -90° + i*90° (cima, direita, baixo, esquerda)
func _slot_dir(i: int) -> Vector2:
	return Vector2.UP.rotated(i * TAU / Inventory.SLOT_COUNT)

func _update() -> void:
	var d := get_viewport().get_mouse_position() - _center()
	hovered = -1
	if d.length() > dead_zone:
		var angle := atan2(d.x, -d.y) # 0 = cima, sentido horário
		hovered = posmod(roundi(angle / (TAU / Inventory.SLOT_COUNT)), Inventory.SLOT_COUNT)
	var mid := (outer_radius + inner_radius) / 2.0
	for i in Inventory.SLOT_COUNT:
		var item: ItemData = _inventory.slots[i] if _inventory else null
		var label := _names[i]
		label.text = "%s\nx%d" % [item.display_name, _inventory.count(item)] if item else "Vazio"
		label.modulate = Color.WHITE if item else EMPTY_TEXT
		label.size = Vector2(120, 40)
		label.position = _center() + _slot_dir(i) * mid + Vector2(-60, 6)
	var shown: ItemData = null
	if _inventory:
		shown = _inventory.slots[hovered] if hovered >= 0 else _inventory.equipped
	_center_title.text = shown.display_name if shown else ""
	_center_title.modulate = shown.color if shown else Color.WHITE
	_center_title.size = Vector2(inner_radius * 2.0, 18)
	_center_title.position = _center() + Vector2(-inner_radius, -26)
	_center_text.text = "ativo" if shown and shown == _inventory.equipped else ("trocar" if shown else "")
	_center_text.size = Vector2(inner_radius * 2.0, 18)
	_center_text.position = _center() + Vector2(-inner_radius, -4)
	queue_redraw()

func _draw() -> void:
	if _inventory == null:
		return
	var c := _center()
	var half := PI / Inventory.SLOT_COUNT
	for i in Inventory.SLOT_COUNT:
		var base := _slot_dir(i).angle()
		var a0 := base - half + 0.04
		var a1 := base + half - 0.04
		var points := PackedVector2Array()
		for k in 17:
			points.append(c + Vector2.from_angle(lerpf(a0, a1, k / 16.0)) * outer_radius)
		for k in 17:
			points.append(c + Vector2.from_angle(lerpf(a1, a0, k / 16.0)) * inner_radius)
		draw_colored_polygon(points, HOVER_COLOR if i == hovered else SECTOR_COLOR)
		if i == _inventory.active_slot and _inventory.slots[i] != null:
			points.append(points[0])
			draw_polyline(points, GOLD, 2.0, true)
		var item: ItemData = _inventory.slots[i]
		if item:
			var p := c + _slot_dir(i) * ((outer_radius + inner_radius) / 2.0) + Vector2(0, -16)
			var diamond := PackedVector2Array([p + Vector2(0, -13), p + Vector2(11, 0), p + Vector2(0, 13), p + Vector2(-11, 0)])
			draw_colored_polygon(diamond, item.color)
	draw_circle(c, inner_radius - 4.0, SECTOR_COLOR)
