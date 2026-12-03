extends Control
class_name InventoryScreen

# Inventário (TDD 12). Armas: arraste do arsenal (ou de outro slot) pra um slot equipado,
# que chama WeaponManager.equip(). O resto ainda espera outros sistemas:
# TODO: consumíveis (equipado + mochila, popup de descrição) -> Inventory.equip()
# TODO: power-ups permanentes (2 slots, escurecidos enquanto não liberados) -> Game.permanents

const SLOT_SIZE := Vector2(120, 72)
const POWERUP_SLOTS := 2

@onready var equipped_row: HBoxContainer = $Center/Panel/VBox/Columns/Weapons/VBox/Equipped
@onready var owned_grid: GridContainer = $Center/Panel/VBox/Columns/Weapons/VBox/Owned
@onready var powerup_slots: VBoxContainer = $Center/Panel/VBox/Columns/Powerups/VBox/Slots
@onready var consumable_list: VBoxContainer = $Center/Panel/VBox/Columns/Consumables/VBox/List

func _ready() -> void:
	for i in POWERUP_SLOTS:
		powerup_slots.add_child(_make_slot(null, "Vazio", true))
	var empty := Label.new()
	empty.text = "Nenhum item"
	empty.modulate = Color(0.6, 0.6, 0.6)
	consumable_list.add_child(empty)

var _weapon_manager: WeaponManager

func open(weapon_manager: WeaponManager) -> void:
	_weapon_manager = weapon_manager
	_fill_weapons(weapon_manager)
	show()

func _on_weapon_dropped(slot_index: int, weapon: Weapon) -> void:
	_weapon_manager.equip(slot_index, weapon)
	_fill_weapons.call_deferred(_weapon_manager) # deferido: estamos dentro do drop de um slot que vai ser recriado

func _fill_weapons(weapon_manager: WeaponManager) -> void:
	for child in equipped_row.get_children() + owned_grid.get_children():
		child.queue_free()
	if weapon_manager == null:
		return

	for i in weapon_manager.max_slots:
		var weapon: Weapon = weapon_manager.slots[i] if i < weapon_manager.slots.size() else null
		var slot := WeaponSlot.new()
		slot.custom_minimum_size = SLOT_SIZE
		slot.setup(weapon, i, weapon != null and weapon == weapon_manager.get_weapon())
		slot.weapon_dropped.connect(_on_weapon_dropped)
		equipped_row.add_child(slot)

	# armas já equipadas ficam escurecidas e não respondem (mockup do GDD)
	for weapon in weapon_manager.weapons:
		var slot := WeaponSlot.new()
		slot.custom_minimum_size = SLOT_SIZE
		slot.setup(weapon, -1)
		if weapon in weapon_manager.slots:
			slot.modulate = Color(0.4, 0.4, 0.4)
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		owned_grid.add_child(slot)

func _make_slot(weapon: Weapon, empty_text: String, dim: bool) -> Control:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.035, 0.035, 0.9)
	style.border_color = Color(0.32, 0.27, 0.19) if dim else Color(0.78, 0.74, 0.66)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.add_theme_stylebox_override("panel", style)

	var sprite := weapon.get_node_or_null("Sprite2D") as Sprite2D if weapon else null
	if sprite and sprite.texture:
		var icon := TextureRect.new()
		icon.texture = sprite.texture
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slot.add_child(icon)
		slot.tooltip_text = weapon.name
	else:
		var label := Label.new()
		label.text = empty_text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.modulate = Color(0.5, 0.5, 0.5)
		slot.add_child(label)
	if dim:
		slot.modulate = Color(0.6, 0.6, 0.6)
	return slot
