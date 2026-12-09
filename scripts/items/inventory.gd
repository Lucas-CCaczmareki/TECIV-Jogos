extends Node
class_name Inventory

# Filho do Player (TDD 10). Bolsa de curas e power-ups temporários (sem limite; stack_max > 0 limita),
# até SLOT_COUNT deles equipados e um ativo (o da tecla de uso, E), e o tempo dos efeitos.
# Toque no E usa o ativo; segurar o E (hold_time, tempo real) desacelera o tempo e abre a roda de
# itens (ItemWheel, na HUD), que escolhe o ativo. A roda só escuta wheel_opened/wheel_closed e
# chama set_active (mesmo esquema do InventoryScreen).
# A bolsa fica salva no Game a cada mudança (como as armas): volta igual depois do game over.
# Os permanentes ficam em Game; aqui eles são aplicados no jogador (o lobo aplica os dele).

signal changed # bolsa, equipados, ativo ou efeitos mudaram (HUD e inventário releem)
signal use_failed(message: String) # tentou usar e não deu (ex: vida cheia)
signal wheel_opened # segurou o E: a roda aparece
signal wheel_closed(confirm: bool) # soltou o E (confirm: a roda escolhe o destacado) ou cancelou

const SLOT_COUNT := 4

## Segurar o E por esse tempo (segundos reais) abre a roda; menos que isso é um toque (usa o ativo)
@export var hold_time := 0.25
## Velocidade do jogo com a roda aberta (igual ao menu do lobo)
@export_range(0.05, 1.0, 0.05) var wheel_time_scale := 0.25

var slots: Array[ItemData] = [] # SLOT_COUNT posições; null = vazio
var active_slot := 0
## O item ativo (o que o toque no E usa)
var equipped: ItemData:
	get:
		return slots[active_slot] if active_slot < slots.size() else null
var wheel_open := false
var _fire_blocked := false # fechou a roda com o clique: não atira até soltar o botão
var _hold := -1.0 # segundos reais segurando o E (< 0: não está segurando)
var _items: Array[ItemData] = [] # ordem em que entraram na bolsa
var _counts := {} # ItemData -> quantidade

var _effects := {} # ItemData -> segundos restantes (tempo de jogo)
var _latest: ItemData # último efeito usado: é o da barra na HUD

@onready var _player := get_parent() as Character

func _ready() -> void:
	slots.resize(SLOT_COUNT)
	Events.permanents_changed.connect(_apply_permanents)
	Events.wolf_menu_opened.connect(_on_wolf_menu_opened)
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

## Guarda na bolsa. Tipo novo entra sozinho no 1º slot vazio (sem ativo, vira o ativo)
func take(item: ItemData) -> bool:
	if not can_take(item):
		return false
	if not _counts.has(item):
		_items.append(item)
	_counts[item] = count(item) + 1
	if not item in slots:
		var free := slots.find(null)
		if free >= 0:
			slots[free] = item
	if equipped == null:
		_pick_next_active()
	_changed()
	return true

## Equipa: já equipado vira o ativo; senão vai pro 1º slot vazio (sem vazio, no lugar do ativo)
func equip(item: ItemData) -> void:
	if item == null or count(item) <= 0:
		return
	var index := slots.find(item)
	if index < 0:
		index = slots.find(null)
		if index < 0:
			index = active_slot
		slots[index] = item
	active_slot = index
	_changed()

## Põe o item num slot (inventário: arrastar). Se ele já estava em outro, os dois trocam.
## null esvazia o slot
func equip_slot(index: int, item: ItemData) -> void:
	if index < 0 or index >= SLOT_COUNT or (item != null and count(item) <= 0):
		return
	var from := slots.find(item) if item != null else -1
	if from >= 0:
		slots[from] = slots[index]
	slots[index] = item
	if equipped == null:
		_pick_next_active()
	_changed()

## Tira o item dos slots (continua na bolsa)
func unequip(item: ItemData) -> void:
	var index := slots.find(item)
	if index >= 0:
		equip_slot(index, null)

## Escolhe o slot ativo (roda de itens / clique no inventário). Slot vazio: nada muda
func set_active(index: int) -> void:
	if index < 0 or index >= SLOT_COUNT or slots[index] == null or index == active_slot:
		return
	active_slot = index
	_changed()

# o ativo acabou ou saiu: o próximo slot com item (em ciclo) vira o ativo
func _pick_next_active() -> void:
	for step in range(1, SLOT_COUNT + 1):
		var index := (active_slot + step) % SLOT_COUNT
		if slots[index] != null:
			active_slot = index
			return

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
	var index := slots.find(item)
	if index >= 0:
		slots[index] = null # acabou: o slot fica livre
	if equipped == null:
		_pick_next_active()

func _changed() -> void:
	_save()
	changed.emit()

# a bolsa vive no Game (o Player é recriado no respawn)
func _save() -> void:
	var saved := []
	for item in _items:
		saved.append([item, _counts[item]])
	Game.inventory_state = {"items": saved, "slots": slots.duplicate(), "active": active_slot}

func _load() -> void:
	_items.clear()
	_counts.clear()
	for entry in Game.inventory_state.get("items", []):
		var item := entry[0] as ItemData
		if item != null and int(entry[1]) > 0:
			_items.append(item)
			_counts[item] = int(entry[1]) if item.stack_max <= 0 else mini(int(entry[1]), item.stack_max)
	slots.fill(null)
	var saved_slots: Array = Game.inventory_state.get("slots", [])
	for i in mini(saved_slots.size(), SLOT_COUNT):
		if saved_slots[i] in _items:
			slots[i] = saved_slots[i]
	if saved_slots.is_empty(): # estado sem slots (seleção de fase / formato antigo): os primeiros da bolsa
		for i in mini(_items.size(), SLOT_COUNT):
			slots[i] = _items[i]
	active_slot = clampi(int(Game.inventory_state.get("active", 0)), 0, SLOT_COUNT - 1)
	var saved_equipped = Game.inventory_state.get("equipped") # formato antigo
	if saved_equipped != null and saved_equipped in slots:
		active_slot = slots.find(saved_equipped)
	if equipped == null:
		_pick_next_active()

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

# ==============================================================================
# TECLA DE USO: toque usa o ativo, segurar abre a roda
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("use_consumable") and not event.is_echo():
		if _can_use():
			_hold = 0.0
	elif event.is_action_released("use_consumable"):
		if wheel_open:
			close_wheel(true)
		elif _hold >= 0.0:
			use()
		_hold = -1.0

## O jogador não atira: roda aberta, ou o clique que escolheu o item ainda está apertado
func blocks_fire() -> bool:
	if _fire_blocked and not Input.is_action_pressed(&"fire"):
		_fire_blocked = false
	return wheel_open or _fire_blocked

func open_wheel() -> void:
	if wheel_open:
		return
	wheel_open = true
	Engine.time_scale = wheel_time_scale
	wheel_opened.emit()

## Fecha a roda (confirm: a roda põe o destacado como ativo). Também fecha sozinha se o jogador
## morrer, travar ou o menu do lobo abrir
func close_wheel(confirm := false) -> void:
	if not wheel_open:
		return
	wheel_open = false
	_hold = -1.0
	_fire_blocked = true
	if is_equal_approx(Engine.time_scale, wheel_time_scale):
		Engine.time_scale = 1.0
	wheel_closed.emit(confirm)

# o menu do lobo manda no tempo: a roda sai sem mexer nele
func _on_wolf_menu_opened() -> void:
	if wheel_open:
		wheel_open = false
		_hold = -1.0
		wheel_closed.emit(false)
	_hold = -1.0

func _exit_tree() -> void:
	close_wheel(false)

func _process(delta: float) -> void:
	if _hold >= 0.0 and not wheel_open:
		_hold += delta / Engine.time_scale
		if not _can_use():
			_hold = -1.0
		elif _hold >= hold_time:
			open_wheel()
	elif wheel_open and not _can_use():
		close_wheel(false)
	for item: ItemData in _effects.keys():
		_effects[item] -= delta
		if _effects[item] <= 0.0:
			_effects.erase(item)
			item.remove(_player)
			changed.emit()
