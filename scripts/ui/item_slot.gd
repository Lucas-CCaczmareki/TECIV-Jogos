extends PanelContainer
class_name ItemSlot

# Slot de item (cura / power-up temporário) do inventário, no mesmo esquema do PermanentSlot:
#   is_key_slot: o slot da tecla de uso (E): aceita drop de um item da bolsa
#   senão: item da bolsa. Clique esquerdo equipa no E, botão direito usa na hora, arrasta pro E
# Passar o mouse mostra o nome e a descrição (ItemTooltip).

signal equip_requested(item: ItemData)
signal use_requested(item: ItemData)

const NORMAL_BORDER := Color(0.78, 0.74, 0.66)
const EQUIPPED_BORDER := Color(0.95, 0.82, 0.45)
const DROP_BORDER := Color(0.55, 0.85, 1.0) # destino válido durante o arrasto
const FONT := preload("res://assets/fonts/public_pixel.ttf")

var item: ItemData
var amount := 0
var is_key_slot := false

var _style := StyleBoxFlat.new()
var _base_border := NORMAL_BORDER

func setup(new_item: ItemData, new_amount: int, key_slot := false, equipped := false) -> void:
	item = new_item
	amount = new_amount
	is_key_slot = key_slot
	_base_border = EQUIPPED_BORDER if equipped or (key_slot and item != null) else NORMAL_BORDER

	_style.bg_color = Color(0.04, 0.035, 0.035, 0.9)
	_style.border_color = _base_border
	_style.set_border_width_all(2)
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
		label.text = "Vazio"
		label.modulate = Color(0.5, 0.5, 0.5)
		return
	var diamond := Polygon2D.new()
	diamond.polygon = PackedVector2Array([Vector2(0, -13), Vector2(11, 0), Vector2(0, 13), Vector2(-11, 0)])
	diamond.color = item.color
	icon.add_child(diamond)
	icon.resized.connect(func(): diamond.position = icon.size / 2.0)
	label.text = "%s\nx%d" % [item.display_name, amount]
	tooltip_text = item.description
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _make_custom_tooltip(_for_text: String) -> Object:
	if item == null:
		return null
	var hint := "Botão direito: usar" if is_key_slot else "Clique: equipar no E  ·  Botão direito: usar"
	return ItemTooltip.make(item.display_name, "%s\n\n%s" % [item.description, hint], item.color)

func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or item == null:
		return
	if button.button_index == MOUSE_BUTTON_LEFT and not is_key_slot:
		equip_requested.emit(item)
		accept_event()
	elif button.button_index == MOUSE_BUTTON_RIGHT:
		use_requested.emit(item)
		accept_event()

func _get_drag_data(_at_position: Vector2) -> Variant:
	if item == null or is_key_slot:
		return null
	var preview := Label.new()
	preview.text = item.display_name
	preview.add_theme_color_override("font_color", item.color)
	preview.add_theme_constant_override("outline_size", 4)
	var holder := Control.new() # centraliza o preview no cursor
	holder.add_child(preview)
	preview.position = Vector2(-40, -10)
	set_drag_preview(holder)
	return {"bag_item": item}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return is_key_slot and data is Dictionary and data.has("bag_item") and data.bag_item != item

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	equip_requested.emit(data.bag_item)

# durante qualquer arrasto, o slot do E se destaca como destino
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and is_key_slot:
		_style.border_color = DROP_BORDER
	elif what == NOTIFICATION_DRAG_END:
		_style.border_color = _base_border
