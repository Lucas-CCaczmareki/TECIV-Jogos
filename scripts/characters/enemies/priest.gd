extends Enemy
class_name Priest

# Sacerdote (GDD 05, TDD 09): não causa dano. Fica atrás dos aliados (do lado oposto ao
# jogador) e foge se o alvo chega perto. A cada pouco decide:
#   - aliado ferido e cura pronta: conjura um campo de cura (HealZone) no chão, nele;
#   - senão, esfera pronta: protege o aliado em combate mais perto do alvo (Hurtbox.set_guarded,
#     anula golpes; o Pulso temporal passa por cima).
# Conjurar leva um tempo curto com o "!" sobre a cabeça; stun/freeze cancelam.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Movimento")
## Alvo mais perto que isso (px): foge
@export var flee_distance: float = 400.0
## Distância (px) atrás do centro dos aliados (do lado oposto ao alvo)
@export var keep_behind: float = 220.0
## Só considera aliados até essa distância (px)
@export var ally_range: float = 900.0

@export_group("Conjurar")
## De quanto em quanto tempo (s) decide o que conjurar
@export var think_interval: float = 0.4
## Tempo (s) conjurando, parado e com o "!" (stun/freeze cancelam)
@export var cast_time: float = 0.5
## Alcance (px) até o aliado
@export var cast_range: float = 650.0

@export_group("Campo de cura")
## Cura quem estiver com a vida abaixo dessa fração
@export_range(0.0, 1.0) var heal_threshold: float = 0.7
@export var heal_radius: float = 180.0
@export var heal_per_tick: int = 8
@export var heal_tick: float = 0.5
@export var heal_duration: float = 5.0
@export var heal_cooldown: float = 8.0

@export_group("Esfera")
## Tempo (s) que a esfera anula golpes
@export var sphere_duration: float = 4.0
@export var sphere_cooldown: float = 10.0
@export var sphere_color: Color = Color(1.0, 0.85, 0.35)
@export_group("")

# ==============================================================================
# NÓS E ESTADO
# ==============================================================================
@onready var sprite: DirectionalSprite = $AnimatedSprite2D

enum Cast { NONE, HEAL, SPHERE }
var casting: Cast = Cast.NONE
var _cast_timer := 0.0
var _cast_target: Enemy
var _cast_point := Vector2.ZERO
var _think_timer := 0.0
var _heal_ready_at := 0.0
var _sphere_ready_at := 0.0
var _clock := 0.0

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _update_movement(delta: float) -> void:
	_clock += delta
	super(delta)
	if state == State.DEAD or state == State.STUN or state == State.FREEZE or state == State.IDLE:
		_update_animation()
		return

	if casting != Cast.NONE:
		_update_cast(delta)
	else:
		_think_timer -= delta
		if _think_timer <= 0.0:
			_think_timer = think_interval
			_decide_cast()
		if casting == Cast.NONE:
			_update_position()
	_update_animation()

# ==============================================================================
# MOVIMENTO
# ==============================================================================
# a perseguição da base (Enemy, estado CHASE) anda até _chase_destination(): o Sacerdote só
# escolhe o ponto (fugir, ficar atrás dos aliados ou parado). Conjurando, fica parado
func _update_position() -> void:
	if not is_instance_valid(target):
		move_velocity = Vector2.ZERO

func _chase_destination() -> Vector2:
	var stay := _nav_anchor.global_position if _nav_anchor else global_position
	var to_target := target.global_position - global_position
	if to_target.length() < flee_distance:
		return stay - to_target.normalized() * 300.0 # foge pro lado oposto ao alvo
	var allies := _allies()
	if allies.is_empty():
		# sozinho: só mantém distância
		if to_target.length() < flee_distance * 1.4:
			return stay - to_target.normalized() * 200.0
		return stay
	var center := Vector2.ZERO
	for ally in allies:
		center += ally.global_position
	center /= allies.size()
	var behind := center + target.global_position.direction_to(center) * keep_behind
	return behind if global_position.distance_to(behind) > 40.0 else stay

func _allies() -> Array[Enemy]:
	var list: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy == self or enemy is Priest or enemy.state == State.DEAD:
			continue
		if enemy.health.health <= 0 or global_position.distance_to(enemy.global_position) > ally_range:
			continue
		list.append(enemy)
	return list

# ==============================================================================
# CONJURAR
# ==============================================================================
func _decide_cast() -> void:
	# 1) cura: o aliado mais ferido (inclui ele mesmo)
	if _clock >= _heal_ready_at:
		var worst: Enemy = null
		var worst_ratio := heal_threshold
		var candidates: Array[Enemy] = _allies()
		candidates.append(self)
		for ally in candidates:
			var ratio := float(ally.health.health) / float(ally.health.max_health)
			if ratio < worst_ratio and global_position.distance_to(ally.global_position) <= cast_range:
				worst_ratio = ratio
				worst = ally
		if worst:
			_start_cast(Cast.HEAL, worst)
			return
	# 2) esfera: aliado em combate mais perto do alvo, sem esfera
	if _clock >= _sphere_ready_at and is_instance_valid(target):
		var best: Enemy = null
		var best_dist := INF
		for ally in _allies():
			if ally.state == State.IDLE or ally.hurtbox == null or ally.hurtbox.is_guarded():
				continue
			if global_position.distance_to(ally.global_position) > cast_range:
				continue
			var d := ally.global_position.distance_to(target.global_position)
			if d < best_dist:
				best_dist = d
				best = ally
		if best:
			_start_cast(Cast.SPHERE, best)

func _start_cast(kind: Cast, ally: Enemy) -> void:
	casting = kind
	_cast_target = ally
	_cast_timer = cast_time
	var feet := ally.get_node_or_null("FeetShape") as Node2D
	_cast_point = feet.global_position if feet else ally.global_position
	move_velocity = Vector2.ZERO
	_show_telegraph_marker(true)

func _update_cast(delta: float) -> void:
	move_velocity = Vector2.ZERO
	_cast_timer -= delta
	if _cast_timer > 0.0:
		return
	var kind := casting
	_end_cast()
	if not is_instance_valid(_cast_target) or _cast_target.state == State.DEAD:
		return
	match kind:
		Cast.HEAL:
			HealZone.spawn(self, _cast_point, heal_radius, heal_per_tick, heal_tick, heal_duration)
			_heal_ready_at = _clock + heal_cooldown
		Cast.SPHERE:
			_cast_target.hurtbox.set_guarded(sphere_duration)
			ShieldBubble.attach_guard(_cast_target, sphere_color)
			_sphere_ready_at = _clock + sphere_cooldown

func _end_cast() -> void:
	casting = Cast.NONE
	_cast_timer = 0.0
	_show_telegraph_marker(false)

# stun, freeze e morte cancelam a conjuração (sem gastar a recarga)
func _cancel_attack() -> void:
	super()
	_end_cast()

# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
func _update_animation() -> void:
	var moving := move_velocity.length_squared() > 1.0 and state != State.DEAD
	if moving:
		sprite.update_facing(move_velocity)
	elif casting != Cast.NONE and is_instance_valid(_cast_target):
		sprite.update_facing(_cast_target.global_position - global_position)
	sprite.play_move(moving)
