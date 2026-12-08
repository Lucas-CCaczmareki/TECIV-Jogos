extends Node
class_name Inventory

# Filho do Player (TDD 10). Bolsa de curas e power-ups temporários (sem limite; stack_max > 0 limita),
# um deles equipado na tecla de uso (E), e o tempo dos efeitos.
# A bolsa fica salva no Game a cada mudança (como as armas): volta igual depois do game over.
# Os permanentes ficam em Game; aqui eles são aplicados no jogador (o lobo aplica os dele).

signal changed # bolsa, equipado ou efeitos mudaram (HUD e inventário releem)
signal use_failed(message: String) # tentou usar e não deu (ex: vida cheia)

var equipped: ItemData # o item da tecla de uso (E)
var _items: Array[ItemData] = [] # ordem em que entraram na bolsa
var _counts := {} # ItemData -> quantidade

var _effects := {} # ItemData -> segundos restantes (tempo de jogo)
var _latest: ItemData # último efeito usado: é o da barra na HUD

@onready var _player := get_parent() as Character

func _ready() -> void:
	Events.permanents_changed.connect(_apply_permanents)
	# já na entrada: as armas do checkpoint são devolvidas depois, com o 3º slot valendo
	_apply_permanents()
	_load()

func _apply_permanents() -> void:
	_player.set_modifier("ammo_mult", Game.permanent_mult(&"ammo_mult"))
	var weapon_manager := _player.get_node_or_null("WeaponManager") as WeaponManager
	if weapon_manager == null:
		return
	weapon_manager.set_extra_slot(Game.permanent_flag(&"extra_weapon_slot"))
	for weapon in weapon_manager.weapons:
		if weapon is RangedWeapon:
			weapon.update_capacity()

# ==============================================================================
# BOLSA
# ==============================================================================
func items() -> Array[ItemData]:
	return _items.duplicate()

func count(item: ItemData) -> int:
	return _counts.get(item, 0)

## Cabe mais um desse na bolsa?
func can_take(item: ItemData) -> bool:
	return item != null and (item.stack_max <= 0 or count(item) < item.stack_max)

## Guarda na bolsa. Sem nada no E, já equipa
func take(item: ItemData) -> bool:
	if not can_take(item):
		return false
	if not _counts.has(item):
		_items.append(item)
	_counts[item] = count(item) + 1
	if equipped == null:
		equipped = item
	_changed()
	return true

## Põe na tecla de uso (null = esvazia)
func equip(item: ItemData) -> void:
	if item != null and count(item) <= 0:
		return
	equipped = item
	_changed()

## Tecla de uso: o equipado
func use() -> bool:
	return use_item(equipped)

## Usa um da bolsa (a tecla ou o botão direito no inventário)
func use_item(item: ItemData) -> bool:
	if item == null or count(item) <= 0 or not _can_use():
		return false
	var companion := get_tree().get_first_node_in_group("companion") as Character
	if item.type == ItemData.Type.HEAL and not item.can_apply(_player, companion):
		use_failed.emit("Vida cheia")
		return false
	_remove_one(item)
	item.apply(_player, companion)
	Audio.play_ui(item.use_sfx)
	if item.duration > 0.0:
		_effects[item] = item.duration # usar de novo o mesmo só renova o tempo
		_latest = item
	_changed()
	return true

func _remove_one(item: ItemData) -> void:
	_counts[item] = count(item) - 1
	if _counts[item] > 0:
		return
	_counts.erase(item)
	_items.erase(item)
	if equipped == item:
		equipped = _items.front() if not _items.is_empty() else null # acabou: equipa o próximo

func _changed() -> void:
	_save()
	changed.emit()

# a bolsa vive no Game (o Player é recriado no respawn)
func _save() -> void:
	var saved := []
	for item in _items:
		saved.append([item, _counts[item]])
	Game.inventory_state = {"items": saved, "equipped": equipped}

func _load() -> void:
	_items.clear()
	_counts.clear()
	for entry in Game.inventory_state.get("items", []):
		var item := entry[0] as ItemData
		if item != null and int(entry[1]) > 0:
			_items.append(item)
			_counts[item] = int(entry[1]) if item.stack_max <= 0 else mini(int(entry[1]), item.stack_max)
	var saved_equipped = Game.inventory_state.get("equipped")
	equipped = saved_equipped if saved_equipped in _items else null

## Efeito mostrado na HUD (null se não há nenhum ativo)
func active_effect() -> ItemData:
	if _effects.has(_latest):
		return _latest
	return _effects.keys().back() if not _effects.is_empty() else null

func remaining(item: ItemData) -> float:
	return _effects.get(item, 0.0)

# morto, travado (menu do lobo) ou atordoado não usa item
func _can_use() -> bool:
	return _player.health.health > 0 and _player.get("can_move") and not _player.is_stunned()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("use_consumable") and not event.is_echo():
		use()

func _process(delta: float) -> void:
	for item: ItemData in _effects.keys():
		_effects[item] -= delta
		if _effects[item] <= 0.0:
			_effects.erase(item)
			item.remove(_player)
			changed.emit()
