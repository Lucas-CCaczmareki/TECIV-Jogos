extends Node
class_name Inventory

# Filho do Player (TDD 10). Guarda UM power-up temporário (GDD: máximo de 1), usa com a tecla própria
# e controla o tempo dos efeitos. Mora no Player, então se perde ao voltar pro checkpoint.
# Os permanentes ficam em Game; aqui eles são aplicados no jogador (o lobo aplica os dele).

signal changed # slot ou efeitos mudaram (HUD e inventário releem)

var consumable: ItemData

var _effects := {} # ItemData -> segundos restantes (tempo de jogo)
var _latest: ItemData # último efeito usado: é o da barra na HUD

@onready var _player := get_parent() as Character

func _ready() -> void:
	Events.permanents_changed.connect(_apply_permanents)
	# já na entrada: as armas do checkpoint são devolvidas depois, com o 3º slot valendo
	_apply_permanents()

func _apply_permanents() -> void:
	_player.set_modifier("ammo_mult", Game.permanent_mult(&"ammo_mult"))
	var weapon_manager := _player.get_node_or_null("WeaponManager") as WeaponManager
	if weapon_manager == null:
		return
	weapon_manager.set_extra_slot(Game.permanent_flag(&"extra_weapon_slot"))
	for weapon in weapon_manager.weapons:
		if weapon is RangedWeapon:
			weapon.update_capacity()

func has_free_slot() -> bool:
	return consumable == null

func take(item: ItemData) -> void:
	consumable = item
	changed.emit()

func use() -> bool:
	if consumable == null or not _can_use():
		return false
	var item := consumable
	consumable = null
	item.apply(_player, get_tree().get_first_node_in_group("companion") as Character)
	if item.duration > 0.0:
		_effects[item] = item.duration # usar de novo o mesmo só renova o tempo
		_latest = item
	changed.emit()
	return true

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
