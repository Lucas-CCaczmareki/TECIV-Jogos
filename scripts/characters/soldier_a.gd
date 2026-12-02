extends Enemy
class_name SoldierA

@export_group("Combate")
@export var attack_range: float # distância máxima para iniciar um ataque

@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var sprite: DirectionalSprite = $AnimatedSprite2D

var _melee_weapon: MeleeWeapon

func _ready() -> void:
	super()

	# O WeaponManager já instancia a arma antes do _ready do SoldierA.
	# Precisamos conectar os sinais da arma para controlar o estado ATTACK.
	_melee_weapon = weapon_manager.get_weapon() as MeleeWeapon
	if _melee_weapon == null:
		push_error("SoldierA: nenhuma MeleeWeapon equipada.")
		return

	# O SoldierA só repassa pro Enemy, que cuida do estado e do lunge.
	_melee_weapon.attack_started.connect(_on_attack_started)
	_melee_weapon.attack_finished.connect(_on_attack_finished)

	_update_animation()

func _update_movement(delta: float) -> void:
	# Enemy cuida de percepção, alvo, navegação e do lunge (estado ATTACK).
	super(delta)

	if state == State.DEAD:
		return

	if state == State.CHASE and is_instance_valid(target) and Engine.get_physics_frames() % 15 == 0:
		print("dist=", snappedf(global_position.distance_to(target.global_position), 1),
			" can_see=", _can_see(target),
			" weapon_attacking=", _melee_weapon.is_attacking)




	# A arma acompanha o alvo selecionado pelo Enemy.
	# Isso também respeita a skill Atrair do lobo (taunt_target).
	if is_instance_valid(target) and (state == State.CHASE or state == State.ATTACK):
		weapon_manager.aim_at(target.global_position)

	# Quando o alvo entra no alcance da espada, para e tenta atacar.
	# (a arma emite attack_started, que leva pro estado ATTACK)
	if state == State.CHASE and _has_target_in_attack_range():
		move_velocity = Vector2.ZERO

		if is_instance_valid(_melee_weapon):
			_melee_weapon.try_attack()

	_update_animation()

func _has_target_in_attack_range() -> bool:
	if not is_instance_valid(target):
		return false

	# Confere a distância até o alvo
	if global_position.distance_squared_to(target.global_position) > attack_range * attack_range:
		return false

	# Evita atacar um alvo que está atrás de uma parede
	return _can_see(target)
	
func _on_attack_started() -> void:
	_enter_attack_state()

func _on_attack_finished() -> void:
	_exit_attack_state()

# Chamado pelo Enemy em stun, freeze e morte.
func _cancel_attack() -> void:
	super() # zera o lunge
	if is_instance_valid(_melee_weapon) and _melee_weapon.is_attacking:
		_melee_weapon.interrupt_attack()

func _update_animation() -> void:
	var moving := state == State.CHASE and move_velocity.length_squared() > 1.0

	if moving:
		sprite.update_facing(move_velocity)
	elif is_instance_valid(target) and _can_see(target):
		sprite.update_facing(target.global_position - global_position)
	
	# se não anda e não enxerga o alvo, mantém a última direção
	sprite.play_move(moving)
