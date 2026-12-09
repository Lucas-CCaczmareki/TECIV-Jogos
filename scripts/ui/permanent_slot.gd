extends PanelContainer
class_name PermanentSlot

# Slot de power-up permanente do inventário, no mesmo esquema do SkillSlot:
#   slot_index >= 0: slot equipado (aceita drop)
#   slot_index == -1: obtidos fora dos slots (só arrasta)

signal permanent_dropped(slot_index: int, item_id: StringName)

const NORMAL_BORDER := Color(0.78, 0.74, 0.66)
const DROP_BORDER := Color(0.55, 0.85, 1.0) # destino válido durante o arrasto

var item: ItemData
var slot_index := -1

var _style := StyleBoxFlat.new()

func setup(new_item: ItemData, new_slot_index: int) -> void:
	item = new_item
	slot_index = new_slot_index

	_style.bg_color = Color(0.04, 0.035, 0.035, 0.9)
	_style.border_color = NORMAL_BORDER
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(4)
	_style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", _style)

	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", 11)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	if item == null:
		label.text = "Vazio"
		label.modulate = Color(0.5, 0.5, 0.5)
	else:
		label.text = item.display_name
		label.modulate = item.color
		tooltip_text = item.description
		mouse_default_cursor_shape = Control.CURSOR_DRAG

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
	return {"permanent": item.id, "from": slot_index}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return slot_index >= 0 and data is Dictionary and data.has("permanent") \
		and (item == null or data.permanent != item.id)

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	permanent_dropped.emit(slot_index, data.permanent)

# durante qualquer arrasto, os slots equipados se destacam como destino
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and slot_index >= 0:
		_style.border_color = DROP_BORDER
	elif what == NOTIFICATION_DRAG_END:
		_style.border_color = NORMAL_BORDER

# popup no estilo do jogo (ItemTooltip) no lugar do tooltip padrão
func _make_custom_tooltip(_for_text: String) -> Object:
	if item == null:
		return null
	return ItemTooltip.make(item.display_name, item.description, item.color)
