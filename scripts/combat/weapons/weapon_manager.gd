extends Node2D
class_name WeaponManager

# @onready var weapon_sprite: Sprite2D = $Weapon
@export_flags_2d_physics var target_mask: int
@export var weapon_scenes: Array[PackedScene]
@export var weapon_pivot: WeaponPivot
@export var max_slots: int = 2 # TDD 06: 2 slots (3 com o Coldre extra). O resto fica no arsenal
@export var start_with_configured_weapons := true

var active_weapon: Weapon
var weapons: Array[Weapon] = [] # todas as possuídas (arsenal)
var slots: Array[Weapon] = [] # aqui vão só as armas equipadas.
var active_weapon_idx: int = 0
var _unlocked_scenes: Array[PackedScene] = []
@onready var _base_slots := max_slots

# envia a ref da weapon ativa
signal weapon_changed(weapon: Weapon)
signal weapon_granted # arma nova no arsenal

func _ready() -> void:
	if start_with_configured_weapons:
		unlock_configured_weapons()
	if active_weapon == null:
		weapon_changed.emit(active_weapon)

func grant_weapon(scene: PackedScene) -> bool:
	if scene == null:
		push_error("WeaponManager '%s' recebeu uma cena de arma nula." % name)
		return false
	if _unlocked_scenes.has(scene):
		return true
	var weapon := scene.instantiate() as Weapon
	if weapon == null:
		push_error("A cena '%s' não instancia uma Weapon." % scene.resource_path)
		return false

	weapon.setup(get_parent(), target_mask)
	weapons.append(weapon)
	_unlocked_scenes.append(scene)
	# só equipa sozinha se ainda houver slot livre; senão vai pro arsenal (troca pelo inventário)
	if slots.size() < max_slots:
		slots.append(weapon)

	if active_weapon == null and slots.has(weapon):
		active_weapon_idx = slots.size() - 1
		active_weapon = weapon
		weapon_pivot.add_child(weapon)
		weapon_changed.emit(active_weapon)
	weapon_granted.emit()
	return true

# cenas das armas possuídas, com as equipadas primeiro (pra voltarem nos mesmos slots)
func get_owned_scenes() -> Array[PackedScene]:
	var owned: Array[PackedScene] = []
	for weapon in slots:
		owned.append(_unlocked_scenes[weapons.find(weapon)])
	for scene in _unlocked_scenes:
		if not owned.has(scene):
			owned.append(scene)
	return owned

func unlock_configured_weapons() -> void:
	for scene in weapon_scenes:
		grant_weapon(scene)

func _process(_delta: float) -> void:
	# TODO: eu preciso bloquear a troca de arma se o cara tiver recém instanciando uma atkscene
	# tem um bug que a atk scene nunca é liberada se eu fizer isso
	if Input.is_action_just_pressed("switch_weapon"):
		switch_weapon();

# Coldre extra: um slot a mais. Sem ele, a 3ª arma volta pro arsenal
func set_extra_slot(value: bool) -> void:
	max_slots = _base_slots + (1 if value else 0)
	if slots.size() <= max_slots:
		return
	slots.resize(max_slots)
	if not slots.has(active_weapon):
		active_weapon_idx = 0
		_set_active(slots[0])

func switch_weapon() -> void:
	if slots.size() < 2 or active_weapon == null:
		return
	active_weapon_idx = (active_weapon_idx + 1) % slots.size() # essa linha faz o papel de vetor circular w
	_set_active(slots[active_weapon_idx])

# Chamado pelo inventário (TDD 06). Se a arma já está em outro slot, os dois trocam de lugar;
# senão ela substitui a do slot, que volta pro arsenal.
func equip(slot_index: int, weapon: Weapon) -> void:
	if weapon == null or not weapons.has(weapon) or slot_index < 0 or slot_index >= max_slots:
		return

	var current_index := slots.find(weapon)
	if current_index == slot_index:
		return
	if slot_index >= slots.size():
		if current_index == -1:
			slots.append(weapon) # slot vazio: só ocupa
	else:
		var previous := slots[slot_index]
		if current_index != -1:
			slots[current_index] = previous
		slots[slot_index] = weapon

	# se o slot da arma em mãos mudou, troca o que está na mão
	active_weapon_idx = clampi(active_weapon_idx, 0, slots.size() - 1)
	if slots[active_weapon_idx] != active_weapon:
		_set_active(slots[active_weapon_idx])

# tira a arma atual da mão e coloca a nova (trocar cancela a recarga, TDD 06)
func _set_active(weapon: Weapon) -> void:
	if active_weapon != null:
		if active_weapon is RangedWeapon:
			active_weapon.cancel_reload()
		active_weapon.stop_sounds() # senão o som pausado volta ao equipar de novo
		if active_weapon.get_parent() == weapon_pivot:
			weapon_pivot.remove_child(active_weapon)
	active_weapon = weapon
	weapon_changed.emit(active_weapon)
	if active_weapon != null:
		weapon_pivot.add_child(active_weapon)
		active_weapon.set_visibility(true)

# o dono diz pra onde mirar (jogador: mouse; inimigo: alvo da IA)
func aim_at(point: Vector2) -> void:
	weapon_pivot.set_aim(point)
	if active_weapon != null:
		active_weapon.aim_at(point) # serve só pra dizer em q ponto do mundo o mouse tá, usado pelo laser

func get_weapon() -> Weapon:
	return active_weapon

# calls the visibility function for the active weapon
func set_weapon_visibility(visibility: bool) -> void:
	if active_weapon != null:
		active_weapon.visible = visibility

# the instances created does not go with the WeaponPivot automatically
# TODO: i should review this later
func _exit_tree() -> void:
	for w in weapons:
		if is_instance_valid(w) and not w.is_inside_tree():
			w.queue_free()
