extends Enemy
class_name SoldierA

@export_group("Flanco")
@export_range(0.0, 1.0) var flank_chance: float = 0.5 # chance de flanquear ao perceber o alvo
@export var flank_distance: float = 250.0 # distância do alvo até o ponto de flanco (px do mundo)
@export_range(0.0, 180.0) var flank_angle_min: float = 90.0 # ângulo em relação à linha alvo -> soldado
@export_range(0.0, 180.0) var flank_angle_max: float = 135.0
@export var flank_timeout: float = 3.0 # desiste e vai direto depois desse tempo
@export var flank_arrival_distance: float = 40.0
@export var flank_abort_distance: float = 130.0 # alvo mais perto que isso: parte pra cima
@export var flank_repath_distance: float = 80.0 # quanto o alvo anda até o ponto ser recalculado

var _is_flanking: bool = false
var _flank_timer: float = 0.0
var _flank_angle: float = 0.0
var _flank_point: Vector2 = Vector2.ZERO
var _flank_target_origin: Vector2 = Vector2.ZERO # onde o alvo estava quando o ponto foi calculado
var _flank_from: Vector2 = Vector2.ZERO # direção alvo -> soldado no início do flanco
var _was_idle: bool = true

@export_group("Combate")
## Passa pelos golpes do combo da arma (slash_1/2/3, thrust_1/2/3...) a cada ataque. Sem isso o
## intervalo entre golpes (aviso + recarga) passa do combo_window e ele sempre usava o 1º
@export var cycle_combo: bool = true
@export_group("")
@onready var weapon_manager: WeaponManager = $WeaponManager
@onready var sprite: DirectionalSprite = $AnimatedSprite2D

var _melee_weapon: MeleeWeapon
var _combo_step := 1 # próximo golpe do combo (cycle_combo)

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
	_flank_timer = maxf(_flank_timer - delta, 0.0)
	super(delta)

	if state == State.DEAD:
		return

	# sorteia só quando sai do IDLE (não a cada golpe ou stun)
	if state == State.IDLE:
		_was_idle = true
		_is_flanking = false
	elif state == State.CHASE and _was_idle:
		_was_idle = false
		_try_start_flank()

	# A arma acompanha o alvo selecionado pelo Enemy.
	# Isso também respeita a skill Atrair do lobo (taunt_target).
	if is_instance_valid(target) and (state == State.CHASE or state == State.ATTACK):
		weapon_manager.aim_at(target.global_position)

	# Quando o alvo entra no alcance da espada, para e avisa o golpe ("!", telegraph_time).
	# No fim do aviso tenta atacar (a arma emite attack_started, que leva pro estado ATTACK).
	# Durante o aviso fica parado e mirando, e golpeia mesmo se o alvo sair do alcance
	if is_telegraphing:
		move_velocity = Vector2.ZERO
		_tick_telegraph(delta)
	elif state == State.CHASE and _has_target_in_attack_range():
		move_velocity = Vector2.ZERO

		if is_instance_valid(_melee_weapon) and _melee_weapon.can_attack():
			_stop_flank()
			_start_attack_telegraph()

	_update_animation()

### Flanco
func _try_start_flank() -> void:
	if not is_instance_valid(target) or randf() >= flank_chance:
		return
	if global_position.distance_to(target.global_position) <= flank_abort_distance:
		return

	_flank_from = target.global_position.direction_to(global_position)
	var angle := deg_to_rad(randf_range(flank_angle_min, flank_angle_max))
	var side := 1.0 if randf() < 0.5 else -1.0

	# se o lado sorteado não tiver espaço, tenta o outro
	for s: float in [side, -side]:
		_flank_angle = angle * s
		if _update_flank_point():
			_is_flanking = true
			_flank_timer = flank_timeout
			_has_path_target = false
			return

# Calcula o ponto de flanco. false se cair fora da malha ou atrás de uma parede
func _update_flank_point() -> bool:
	var map := nav_agent.get_navigation_map()
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return false

	var wanted := target.global_position + _flank_from.rotated(_flank_angle) * flank_distance
	var point := NavigationServer2D.map_get_closest_point(map, wanted)
	if point.distance_to(wanted) > flank_distance * 0.35:
		return false

	var ray := PhysicsRayQueryParameters2D.create(target.global_position, point, vision_ray.collision_mask)
	if not get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
		return false

	_flank_point = point
	_flank_target_origin = target.global_position
	return true

func _stop_flank() -> void:
	if not _is_flanking:
		return
	_is_flanking = false
	_has_path_target = false # força a rota nova até o alvo
	_path_timer = 0.0

func _chase_destination() -> Vector2:
	if not _is_flanking:
		return super()

	if _flank_timer <= 0.0 \
			or global_position.distance_to(target.global_position) <= flank_abort_distance \
			or global_position.distance_to(_flank_point) <= flank_arrival_distance:
		_stop_flank()
		return super()

	if target.global_position.distance_to(_flank_target_origin) >= flank_repath_distance:
		if not _update_flank_point():
			_stop_flank()
			return super()

	return _flank_point

# levar dano interrompe o flanco
func take_damage(amount: int) -> void:
	_stop_flank()
	super(amount)

func _has_target_in_attack_range() -> bool:
	if not is_instance_valid(target):
		return false

	# Confere a distância até o alvo (da ponta da arma). Encostado no alvo também vale: a ponta
	# pode ficar do lado do corpo e passar do alcance (lança contra um alvo parado), e ele travava
	if not _melee_weapon.is_target_in_range(target) and not _touching(target):
		return false

	# Evita atacar um alvo que está atrás de uma parede
	return _can_see(target)
	
# bateu no alvo no último movimento (move_and_slide)
func _touching(node: Node) -> bool:
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_collider() == node:
			return true
	return false

# zona de perigo do golpe: a área de dano da arma (AtkScene) nasce na ponta e vai na direção
# do alvo (mais o avanço). Como a área pode girar com o golpe, a cápsula usa o maior lado como
# raio (cobre o arco inteiro). O dano só liga no frame de impacto: entra no tempo avisado
func _start_attack_telegraph() -> void:
	var tip: Vector2 = _melee_weapon.tip.global_position if is_instance_valid(_melee_weapon.tip) else global_position
	var direction := global_position.direction_to(target.global_position)
	var profile := _melee_weapon.hit_profile()
	var size: Vector2 = profile["size"]
	var lunge := lunge_distance * absf(global_scale.x)
	var to := tip + direction * (minf(size.x, size.y) * 0.5 + lunge)
	_start_telegraph(tip, to, maxf(size.x, size.y) * 0.5, -1.0, profile["delay"])

# fim do aviso: o golpe sai (se ainda estiver perseguindo: stun/freeze já cancelaram o aviso)
func _on_telegraph_finished() -> void:
	if state != State.CHASE or not is_instance_valid(_melee_weapon):
		_end_threat()
		return
	if cycle_combo:
		_melee_weapon.combo_count = _combo_step
	_melee_weapon.try_attack()
	if not _melee_weapon.is_attacking:
		_end_threat() # a arma recusou (cooldown): não houve golpe
	elif cycle_combo:
		_combo_step = _combo_step % maxi(1, _melee_weapon.max_combo) + 1

func _on_attack_started() -> void:
	_stop_flank()
	_enter_attack_state()

func _on_attack_finished() -> void:
	_end_threat() # o golpe acabou: a zona de perigo some
	_exit_attack_state()

# Chamado pelo Enemy em stun, freeze e morte.
func _cancel_attack() -> void:
	super() # zera o lunge
	_stop_flank()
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
