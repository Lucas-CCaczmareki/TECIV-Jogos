extends Control
class_name InventoryScreen

# Inventário (TDD 12). Armas: arraste do arsenal (ou de outro slot) pra um slot equipado,
# que chama WeaponManager.equip(). O resto ainda espera outros sistemas:
# Itens (meio): bolsa de curas e power-ups temporários (até 2 de cada). Clique ou arrasto pro
# slot do E equipa, botão direito usa na hora. Passar o mouse mostra a descrição (ItemTooltip).
# Permanentes: 2 slots; arraste um dos obtidos (ou o do outro slot) pra equipar -> Game.equip_permanent()

const SLOT_SIZE := Vector2(80, 80) # quadrado com o sprite da arma (2 colunas)
const PERMANENT_SIZE := Vector2(130, 44)
const ITEM_SIZE := Vector2(96, 84)

@onready var equipped_row: GridContainer = $Center/Panel/VBox/Columns/Weapons/VBox/Equipped
@onready var owned_grid: GridContainer = $Center/Panel/VBox/Columns/Weapons/VBox/Owned
@onready var powerup_slots: VBoxContainer = $Center/Panel/VBox/Columns/Powerups/VBox/Slots
@onready var powerup_owned: VBoxContainer = $Center/Panel/VBox/Columns/Powerups/VBox/Owned
@onready var item_key_row: HBoxContainer = $Center/Panel/VBox/Columns/Consumables/VBox/Equipped
@onready var item_grid: GridContainer = $Center/Panel/VBox/Columns/Consumables/VBox/Owned
@onready var item_key_label: Label = $Center/Panel/VBox/Columns/Consumables/VBox/EquippedLabel
# skills do lobo (TDD 08/10): estado no Game; some até o lobo ser encontrado
@onready var wolf_skills_panel: Control = $Center/Panel/VBox/WolfSkills
@onready var wolf_equipped_row: HBoxContainer = $Center/Panel/VBox/WolfSkills/VBox/Row/Equipped
@onready var wolf_owned_row: HBoxContainer = $Center/Panel/VBox/WolfSkills/VBox/Row/Owned

const SKILL_SLOT_SIZE := Vector2(130, 60)

var _weapon_manager: WeaponManager
var _inventory: Inventory

func open(weapon_manager: WeaponManager) -> void:
	_weapon_manager = weapon_manager
	_fill_weapons(weapon_manager)
	_fill_wolf_skills()
	_fill_consumable(weapon_manager)
	_fill_permanents()
	show()

func _fill_permanents() -> void:
	for child in powerup_slots.get_children() + powerup_owned.get_children():
		child.queue_free()
	for i in Game.PERMANENT_SLOTS:
		powerup_slots.add_child(_make_permanent(Game.permanents_equipped[i], i))
	for id in Game.permanents_owned:
		if not id in Game.permanents_equipped:
			powerup_owned.add_child(_make_permanent(id, -1))

func _make_permanent(id: StringName, slot_index: int) -> PermanentSlot:
	var slot := PermanentSlot.new()
	slot.custom_minimum_size = PERMANENT_SIZE
	slot.setup(Game.get_permanent(id), slot_index)
	slot.permanent_dropped.connect(_on_permanent_dropped)
	return slot

func _on_permanent_dropped(slot_index: int, item_id: StringName) -> void:
	Game.equip_permanent(slot_index, item_id)
	# deferido: estamos dentro do drop de um slot que vai ser recriado.
	# Armas e skills também: Coldre e Runa mudam o número de slots
	_refresh_after_permanent.call_deferred()

func _refresh_after_permanent() -> void:
	_fill_permanents()
	_fill_weapons(_weapon_manager)
	_fill_wolf_skills()

func _fill_consumable(weapon_manager: WeaponManager) -> void:
	_inventory = null
	if weapon_manager != null:
		_inventory = weapon_manager.get_parent().get_node_or_null("Inventory") as Inventory
	_fill_items()

func _fill_items() -> void:
	for child in item_key_row.get_children() + item_grid.get_children():
		child.queue_free()
	item_key_label.text = "ITEM NO BOTÃO %s" % UIKeys.key_name(&"use_consumable")
	var equipped: ItemData = _inventory.equipped if _inventory else null
	item_key_row.add_child(_make_item(equipped, _inventory.count(equipped) if equipped else 0, true))
	if _inventory == null:
		return
	for item in _inventory.items():
		item_grid.add_child(_make_item(item, _inventory.count(item), false, item == equipped))

func _make_item(item: ItemData, amount: int, key_slot: bool, equipped := false) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.custom_minimum_size = ITEM_SIZE
	slot.setup(item, amount, key_slot, equipped)
	slot.equip_requested.connect(_on_item_equip)
	slot.use_requested.connect(_on_item_use)
	return slot

# deferido: estamos dentro do clique/drop de um slot que vai ser recriado
func _on_item_equip(item: ItemData) -> void:
	if _inventory:
		_inventory.equip(item)
	_fill_items.call_deferred()

func _on_item_use(item: ItemData) -> void:
	if _inventory:
		_inventory.use_item(item)
	_fill_items.call_deferred()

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
