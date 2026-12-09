extends PanelContainer
class_name ItemSlot

# Slot de item (cura / power-up temporário) do inventário, no mesmo esquema do PermanentSlot:
#   is_key_slot: um dos Inventory.SLOT_COUNT slots equipados (slot_index). Aceita drop de um item da
#     bolsa ou de outro slot (trocam). Clique esquerdo deixa ativo (o do E), botão direito usa,
#     arrastar pra bolsa desequipa
#   senão: item da bolsa. Clique esquerdo equipa, botão direito usa na hora, arrasta pra um slot
# Passar o mouse mostra o nome e a descrição (ItemTooltip).

signal equip_requested(item: ItemData)
signal use_requested(item: ItemData)
signal slot_dropped(slot_index: int, item: ItemData) # item solto num slot equipado
signal activate_requested(slot_index: int) # clique num slot equipado
signal unequip_requested(item: ItemData) # equipado arrastado de volta pra bolsa

const NORMAL_BORDER := Color(0.78, 0.74, 0.66)
const EQUIPPED_BORDER := Color(0.95, 0.82, 0.45)
const SLOT_BORDER := Color(0.62, 0.55, 0.42) # slot equipado que não é o ativo
const DROP_BORDER := Color(0.55, 0.85, 1.0) # destino válido durante o arrasto
const FONT := preload("res://assets/fonts/public_pixel.ttf")

var item: ItemData
var amount := 0
var is_key_slot := false
var slot_index := -1
var is_active := false

var _style := StyleBoxFlat.new()
var _base_border := NORMAL_BORDER

## key_slot: slot equipado número index (active: é o do E). Senão, item da bolsa (equipped: está num slot)
func setup(new_item: ItemData, new_amount: int, key_slot := false, equipped := false, index := -1, active := false) -> void:
	item = new_item
	amount = new_amount
	is_key_slot = key_slot
	slot_index = index
	is_active = active
	if key_slot:
		_base_border = EQUIPPED_BORDER if active and item != null else (SLOT_BORDER if item != null else NORMAL_BORDER)
	else:
		_base_border = EQUIPPED_BORDER if equipped else NORMAL_BORDER

	_style.bg_color = Color(0.04, 0.035, 0.035, 0.9)
	_style.border_color = _base_border
	_style.set_border_width_all(3 if is_active and item != null else 2)
	_style.set_corner_radius_all(4)
	_style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", _style)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	var icon := Control.new() # losango com a cor do item (mesmo ícone do chão e da HUD)
	icon.custom_minimum_size = Vector2(0, 30)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)

	if item == null:
		label.text = "Vazio" if not key_slot else "Slot %d\nvazio" % (index + 1)
		label.modulate = Color(0.5, 0.5, 0.5)
		return
	var diamond := Polygon2D.new()
	diamond.polygon = PackedVector2Array([Vector2(0, -13), Vector2(11, 0), Vector2(0, 13), Vector2(-11, 0)])
	diamond.color = item.color
	icon.add_child(diamond)
	icon.resized.connect(func(): diamond.position = icon.size / 2.0)
	label.text = "%s\nx%d" % [item.display_name, amount]
	if key_slot and active:
		label.text += "\nATIVO"
	tooltip_text = item.description
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _make_custom_tooltip(_for_text: String) -> Object:
	if item == null:
		return null
	var hint := "Clique: deixar ativo (E)  ·  Botão direito: usar  ·  Arraste pra bolsa: desequipar" if is_key_slot else "Clique ou arraste: equipar  ·  Botão direito: usar"
	return ItemTooltip.make(item.display_name, "%s\n\n%s" % [item.description, hint], item.color)

func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or item == null:
		return
	if button.button_index == MOUSE_BUTTON_LEFT:
		if is_key_slot:
			activate_requested.emit(slot_index)
		else:
			equip_requested.emit(item)
		accept_event()
	elif button.button_index == MOUSE_BUTTON_RIGHT:
		use_requested.emit(item)
		accept_event()

func _get_drag_data(_at_position: Vector2) -> Variant:
	if item == null:
		return null
	var preview := Label.new()
	preview.text = item.display_name
	preview.add_theme_color_override("font_color", item.color)
	preview.add_theme_constant_override("outline_size", 4)
	var holder := Control.new() # centraliza o preview no cursor
	holder.add_child(preview)
	preview.position = Vector2(-40, -10)
	set_drag_preview(holder)
	return {"slot_item": item, "from_slot": slot_index} if is_key_slot else {"bag_item": item}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if is_key_slot: # da bolsa ou de outro slot
		var dropped: ItemData = data.get("bag_item", data.get("slot_item"))
		return dropped != null and dropped != item
	return data.has("slot_item") # equipado de volta pra bolsa

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if is_key_slot:
		slot_dropped.emit(slot_index, data.get("bag_item", data.get("slot_item")))
	else:
		unequip_requested.emit(data.slot_item)

# durante um arrasto, os slots equipados se destacam como destino
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and is_key_slot:
		_style.border_color = DROP_BORDER
	elif what == NOTIFICATION_DRAG_END:
		_style.border_color = _base_border
