extends PanelContainer
class_name SkillSlot

# Slot de skill do lobo no inventário (TDD 08/10), no mesmo esquema do WeaponSlot:
#   slot_index >= 0: slot equipado (aceita drop)
#   slot_index == -1: skills liberadas (só arrasta)
# Skill bloqueada aparece escurecida e não arrasta.

signal skill_dropped(slot_index: int, skill_id: StringName)

const NORMAL_BORDER := Color(0.78, 0.74, 0.66)
const SKILL_BORDER := Color(0.5, 0.93, 1.0) # cor do Vínculo
const DROP_BORDER := Color(0.55, 0.85, 1.0) # destino válido durante o arrasto

var skill: WolfSkill
var slot_index := -1
var locked := false

var _style := StyleBoxFlat.new()

func setup(new_skill: WolfSkill, new_slot_index: int, is_locked := false) -> void:
	skill = new_skill
	slot_index = new_slot_index
	locked = is_locked

	_style.bg_color = Color(0.04, 0.035, 0.035, 0.9)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(4)
	_style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", _style)
	_reset_border()

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	if skill and skill.icon:
		var icon := TextureRect.new()
		icon.texture = skill.icon
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon)
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", 10)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	if skill == null:
		label.text = "Vazio"
		label.modulate = Color(0.5, 0.5, 0.5)
	elif locked:
		label.text = "%s\n(bloqueada)" % skill.display_name
		modulate = Color(0.45, 0.45, 0.45)
	else:
		label.text = skill.display_name
		tooltip_text = skill.display_name
		mouse_default_cursor_shape = Control.CURSOR_DRAG

func _get_drag_data(_at_position: Vector2) -> Variant:
	if skill == null or locked:
		return null
	var preview := Label.new()
	preview.text = skill.display_name
	preview.add_theme_color_override("font_color", SKILL_BORDER)
	preview.add_theme_constant_override("outline_size", 4)
	var holder := Control.new() # centraliza o preview no cursor
	holder.add_child(preview)
	preview.position = Vector2(-40, -10)
	set_drag_preview(holder)
	return {"wolf_skill": skill.id, "from": slot_index}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return slot_index >= 0 and data is Dictionary and data.has("wolf_skill") \
		and (skill == null or data.wolf_skill != skill.id)

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	skill_dropped.emit(slot_index, data.wolf_skill)

# durante qualquer arrasto, os slots equipados se destacam como destino
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and slot_index >= 0:
		_style.border_color = DROP_BORDER
	elif what == NOTIFICATION_DRAG_END:
		_reset_border()

func _reset_border() -> void:
	_style.border_color = SKILL_BORDER if slot_index >= 0 and skill != null else NORMAL_BORDER

# popup no estilo do jogo (ItemTooltip) no lugar do tooltip padrão
func _make_custom_tooltip(_for_text: String) -> Object:
	if skill == null:
		return null
	var body := "Custo: %d de Vínculo" % roundi(skill.cost)
	if skill.description != "":
		body = "%s\n\n%s" % [skill.description, body]
	return ItemTooltip.make(skill.display_name, body)
