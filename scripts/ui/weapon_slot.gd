extends PanelContainer
class_name WeaponSlot

# Slot de arma do inventário com arrastar e soltar.
#   slot_index >= 0: slot equipado (aceita drop)
#   slot_index == -1: arsenal (só arrasta)

signal weapon_dropped(slot_index: int, weapon: Weapon)

const NORMAL_BORDER := Color(0.78, 0.74, 0.66)
const ACTIVE_BORDER := Color(0.95, 0.78, 0.4) # arma em mãos
const DROP_BORDER := Color(0.55, 0.85, 1.0) # destino válido durante o arrasto

var weapon: Weapon
var slot_index := -1
var active := false

var _style := StyleBoxFlat.new()

func setup(new_weapon: Weapon, new_slot_index: int, is_active := false) -> void:
	weapon = new_weapon
	slot_index = new_slot_index
	active = is_active

	_style.bg_color = Color(0.04, 0.035, 0.035, 0.9)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(4)
	_style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", _style)
	_reset_border()

	var texture := _weapon_texture()
	if texture:
		var icon := TextureRect.new()
		icon.texture = texture
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		tooltip_text = weapon.name
		mouse_default_cursor_shape = Control.CURSOR_DRAG
	else:
		var label := Label.new()
		label.text = "Vazio"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.modulate = Color(0.5, 0.5, 0.5)
		add_child(label)

func _weapon_texture() -> Texture2D:
	var sprite := weapon.get_node_or_null("Sprite2D") as Sprite2D if weapon else null
	return sprite.texture if sprite else null

func _get_drag_data(_at_position: Vector2) -> Variant:
	if weapon == null:
		return null
	var preview := TextureRect.new()
	preview.texture = _weapon_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.size = size * 0.9
	preview.position = -preview.size / 2.0
	preview.modulate.a = 0.85
	var holder := Control.new() # centraliza o preview no cursor
	holder.add_child(preview)
	set_drag_preview(holder)
	return {"weapon": weapon, "from": slot_index}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return slot_index >= 0 and data is Dictionary and data.get("weapon") is Weapon and data.weapon != weapon

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	weapon_dropped.emit(slot_index, data.weapon)

# durante qualquer arrasto, os slots equipados se destacam como destino
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and slot_index >= 0:
		_style.border_color = DROP_BORDER
	elif what == NOTIFICATION_DRAG_END:
		_reset_border()

func _reset_border() -> void:
	_style.border_color = ACTIVE_BORDER if active else NORMAL_BORDER

# popup no estilo do jogo (ItemTooltip) no lugar do tooltip padrão
func _make_custom_tooltip(_for_text: String) -> Object:
	if weapon == null:
		return null
	var body := "Dano: %d" % weapon.damage
	if weapon is RangedWeapon:
		body += "  ·  Pente: %d" % (weapon as RangedWeapon).get_capacity()
	return ItemTooltip.make(weapon.name, body + "\nArraste pra um slot equipado.")
