extends Control
class_name InventoryScreen

# Inventário (TDD 12). Armas: arraste do arsenal (ou de outro slot) pra um slot equipado,
# que chama WeaponManager.equip(). O resto ainda espera outros sistemas:
# Consumível: mostra o que está no slot (é um só, usado com a tecla própria).
# TODO: power-ups permanentes (2 slots, escurecidos enquanto não liberados) -> Game.permanents

const SLOT_SIZE := Vector2(120, 72)
const POWERUP_SLOTS := 2

@onready var equipped_row: HBoxContainer = $Center/Panel/VBox/Columns/Weapons/VBox/Equipped
@onready var owned_grid: GridContainer = $Center/Panel/VBox/Columns/Weapons/VBox/Owned
@onready var powerup_slots: VBoxContainer = $Center/Panel/VBox/Columns/Powerups/VBox/Slots
@onready var consumable_list: VBoxContainer = $Center/Panel/VBox/Columns/Consumables/VBox/List
# skills do lobo (TDD 08/10): estado no Game; some até o lobo ser encontrado
@onready var wolf_skills_panel: Control = $Center/Panel/VBox/WolfSkills
@onready var wolf_equipped_row: HBoxContainer = $Center/Panel/VBox/WolfSkills/VBox/Row/Equipped
@onready var wolf_owned_row: HBoxContainer = $Center/Panel/VBox/WolfSkills/VBox/Row/Owned

const SKILL_SLOT_SIZE := Vector2(130, 60)

func _ready() -> void:
	for i in POWERUP_SLOTS:
		powerup_slots.add_child(_make_slot(null, "Vazio", true))

var _weapon_manager: WeaponManager

func open(weapon_manager: WeaponManager) -> void:
	_weapon_manager = weapon_manager
	_fill_weapons(weapon_manager)
	_fill_wolf_skills()
	_fill_consumable(weapon_manager)
	show()

func _fill_consumable(weapon_manager: WeaponManager) -> void:
	for child in consumable_list.get_children():
		child.queue_free()
	var inventory: Inventory = null
	if weapon_manager != null:
		inventory = weapon_manager.get_parent().get_node_or_null("Inventory") as Inventory
	var item: ItemData = inventory.consumable if inventory else null
	var label := Label.new()
	label.text = "%s\n%s" % [item.display_name, item.description] if item else "Nenhum item"
	label.modulate = item.color if item else Color(0.6, 0.6, 0.6)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 160.0
	consumable_list.add_child(label)

func _on_wolf_skill_dropped(slot_index: int, skill_id: StringName) -> void:
	Game.equip_wolf_skill(slot_index, skill_id) # o lobo e a HUD do menu releem pelo Events
	_fill_wolf_skills.call_deferred() # deferido: estamos dentro do drop de um slot que vai ser recriado

func _fill_wolf_skills() -> void:
	for child in wolf_equipped_row.get_children() + wolf_owned_row.get_children():
		child.queue_free()
	wolf_skills_panel.visible = Game.companion_met
	if not Game.companion_met:
		return
	for i in Game.wolf_skill_slots():
		var id: StringName = Game.wolf_skills_equipped[i] if i < Game.wolf_skills_equipped.size() else &""
		var slot := SkillSlot.new()
		slot.custom_minimum_size = SKILL_SLOT_SIZE
		slot.setup(Game.get_wolf_skill(id), i)
		slot.skill_dropped.connect(_on_wolf_skill_dropped)
		wolf_equipped_row.add_child(slot)
	# todas as skills: as equipadas escurecidas (como as armas), as bloqueadas com aviso
	for id in Game.WOLF_SKILLS:
		var slot := SkillSlot.new()
		slot.custom_minimum_size = SKILL_SLOT_SIZE
		slot.setup(Game.get_wolf_skill(id), -1, not id in Game.wolf_skills_unlocked)
		if id in Game.wolf_skills_equipped:
			slot.modulate = Color(0.4, 0.4, 0.4)
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wolf_owned_row.add_child(slot)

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
