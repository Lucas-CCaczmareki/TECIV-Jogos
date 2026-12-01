extends Node2D
class_name WeaponManager

# @onready var weapon_sprite: Sprite2D = $Weapon
@export_flags_2d_physics var target_mask: int
@export var weapon_scenes: Array[PackedScene]
@export var weapon_pivot: WeaponPivot
@export var max_slots: int = 4 # padrao é 2, ta 4 pra testar as armas
@export var start_with_configured_weapons := true

var active_weapon: Weapon
var weapons: Array[Weapon] = []
var slots: Array[Weapon] = [] # aqui vão só as armas equipadas.
var active_weapon_idx: int = 0
var _unlocked_scenes: Array[PackedScene] = []

# envia a ref da weapon ativa
signal weapon_changed(weapon: Weapon)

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
	if slots.size() >= max_slots:
		push_error("WeaponManager '%s' excedeu o limite de slots." % name)
		return false

	var weapon := scene.instantiate() as Weapon
	if weapon == null:
		push_error("A cena '%s' não instancia uma Weapon." % scene.resource_path)
		return false

	weapon.setup(get_parent(), target_mask)
	weapons.append(weapon)
	slots.append(weapon)
	_unlocked_scenes.append(scene)

	if active_weapon == null:
		active_weapon_idx = slots.size() - 1
		active_weapon = weapon
		weapon_pivot.add_child(weapon)
		weapon_changed.emit(active_weapon)
	return true

func unlock_configured_weapons() -> void:
	for scene in weapon_scenes:
		grant_weapon(scene)

func _process(_delta: float) -> void:
	# TODO: eu preciso bloquear a troca de arma se o cara tiver recém instanciando uma atkscene
	# tem um bug que a atk scene nunca é liberada se eu fizer isso
	if Input.is_action_just_pressed("switch_weapon"):
		switch_weapon();

func switch_weapon() -> void:
	if slots.size() < 2 or active_weapon == null:
		return
	if active_weapon is RangedWeapon:
		active_weapon.cancel_reload()
	
	weapon_pivot.remove_child(active_weapon)
	active_weapon_idx = (active_weapon_idx + 1) % slots.size() # essa linha faz o papel de vetor circular w
	active_weapon = slots[active_weapon_idx]
	emit_signal("weapon_changed", active_weapon)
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
