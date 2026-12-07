extends Enemy
class_name Tank

# Tank (GDD 05, TDD 09): lento e muito resistente, com escudo frontal que bloqueia tiro,
# golpe e mordida que chegam pela frente (ShieldedHurtbox). Só leva dano pelas costas.
# Gira devagar pra encarar o alvo: o lobo atraindo ele (Atrair) expõe as costas pro jogador.
# O golpe só sai com o alvo na frente.
# O Pulso temporal (Character.take_damage direto) ignora o escudo.
# Sem arma (como o Slime): bate com o próprio corpo num combo de dois golpes, soco (A) e
# pancada no chão (B), cada um com aviso. O dano é uma AreaStrike criada no fim de cada aviso,
# e a animação é acelerada pra que o quadro de impacto caia exatamente nesse instante.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Escudo")
## Velocidade (graus/s) com que gira pra encarar o alvo
@export var turn_speed_deg: float = 90.0
## Só golpeia com o alvo dentro desse cone (graus) à frente
@export var attack_arc_deg: float = 70.0
## Distância (px) do centro do corpo até o arco do escudo
@export var shield_radius: float = 95.0
@export var spark_color: Color = Color(1.0, 0.85, 0.4)

@export_group("Combo")
## Começa o combo com o alvo até essa distância (px do sprite, multiplicado pela escala)
@export var attack_range: float = 40.0
## Golpe A (soco): o aviso é o telegraph_time. Distância e raio em px do sprite
@export var strike_a_reach: float = 30.0
@export var strike_a_radius: float = 14.0
@export var strike_a_damage: float = 25.0
@export var strike_a_knockback: float = 300.0
## Golpe B (pancada no chão): aviso próprio, logo depois do soco
@export var strike_b_windup: float = 0.5
@export var strike_b_reach: float = 44.0
@export var strike_b_radius: float = 22.0
@export var strike_b_damage: float = 30.0
@export var strike_b_knockback: float = 450.0
## Stun (s) da pancada em quem é atingido (0 = sem stun)
@export var strike_b_stun: float = 0.0
## Tempo (s) depois do combo antes de poder atacar de novo
@export var attack_cooldown: float = 1.5
## Camadas que os golpes acertam (hurtbox do player e do lobo)
@export_flags_2d_physics var strike_mask: int = 512 | 1024

@export_group("Animação")
## Quadro (0 = primeiro) em que o golpe acerta, em attack_a_* e attack_b_*
@export var strike_a_impact_frame: int = 4
@export var strike_b_impact_frame: int = 5
@export_group("")

# ==============================================================================
# ESTADO
# ==============================================================================
var facing := Vector2.LEFT
var _arc: ShieldArc
@onready var _shield := hurtbox as ShieldedHurtbox
@onready var sprite: DirectionalSprite = $AnimatedSprite2D

# etapa do combo: aviso do soco, resto do soco, aviso da pancada, resto da pancada
enum Combo { NONE, WINDUP_A, RECOVER_A, WINDUP_B, RECOVER_B }
var combo := Combo.NONE
var _combo_timer := 0.0 # tempo que falta da animação depois do impacto (RECOVER_*)
var _cooldown_timer := 0.0
var _strike_dir := Vector2.LEFT # direção travada do combo

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super()
	if _shield == null:
		push_error("Tank: o Hurtbox precisa do script ShieldedHurtbox.")
	else:
		_shield.hit_blocked.connect(_on_hit_blocked)
	_arc = ShieldArc.new()
	_arc.radius = shield_radius
	if _shield:
		_arc.arc_deg = _shield.shield_arc_deg
	add_child(_arc)
	_sync_shield()

func _update_movement(delta: float) -> void:
	_turn(delta)
	_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)
	super(delta) # Enemy: percepção, alvo, navegação, stun e freeze
	if state != State.DEAD:
		_update_combo(delta)
	_sync_shield()
	_update_animation()

# gira o facing em direção ao alvo, no máximo turn_speed por segundo (parado no stun/freeze)
func _turn(delta: float) -> void:
	if state == State.DEAD or state == State.STUN or state == State.FREEZE:
		return
	if combo != Combo.NONE:
		return # no meio do combo o corpo (e o escudo) fica travado
	if not is_instance_valid(target) or state == State.IDLE:
		return
	var desired := global_position.direction_to(target.global_position)
	if desired.is_zero_approx():
		return
	var step := deg_to_rad(turn_speed_deg) * delta
	facing = facing.rotated(clampf(facing.angle_to(desired), -step, step)).normalized()

func _sync_shield() -> void:
	if _shield:
		_shield.facing = facing
	if _arc:
		_arc.global_position = _shield.global_position if _shield else global_position
		_arc.global_rotation = facing.angle()
		_arc.visible = state != State.DEAD

# ==============================================================================
# ATAQUE
# ==============================================================================
# além do alcance, o alvo precisa estar na frente (o escudo vira junto) e à vista
func _has_target_in_attack_range() -> bool:
	if not is_instance_valid(target):
		return false
	if global_position.distance_to(target.global_position) > attack_range * absf(global_scale.x):
		return false
	var dir := global_position.direction_to(target.global_position)
	if absf(facing.angle_to(dir)) > deg_to_rad(attack_arc_deg) * 0.5:
		return false
	return _has_clear_line_of_sight(target)

# Fluxo: CHASE com o alvo no alcance → aviso do soco (WINDUP_A) → soco → resto da animação
# (RECOVER_A) → aviso da pancada (WINDUP_B) → pancada → resto (RECOVER_B) → volta ao CHASE
func _update_combo(delta: float) -> void:
	match combo:
		Combo.NONE:
			if state == State.CHASE and _cooldown_timer <= 0.0 and _has_target_in_attack_range():
				_start_combo()
		Combo.WINDUP_A, Combo.WINDUP_B:
			_tick_telegraph(delta) # no fim chama _on_telegraph_finished
		Combo.RECOVER_A:
			_combo_timer -= delta
			if _combo_timer <= 0.0:
				_start_strike(Combo.WINDUP_B)
		Combo.RECOVER_B:
			_combo_timer -= delta
			if _combo_timer <= 0.0:
				_finish_combo()

func _start_combo() -> void:
	_enter_attack_state() # parado no ATTACK até o fim do combo
	if state != State.ATTACK:
		return
	_strike_dir = facing
	_start_strike(Combo.WINDUP_A)

# começa o aviso de um golpe e a animação dele, no ritmo do aviso
func _start_strike(step: Combo) -> void:
	combo = step
	var is_a := step == Combo.WINDUP_A
	var windup := telegraph_time if is_a else strike_b_windup
	var center := _strike_center(is_a)
	var radius := (strike_a_radius if is_a else strike_b_radius) * absf(global_scale.x)
	_play_strike_animation("attack_a" if is_a else "attack_b", \
			strike_a_impact_frame if is_a else strike_b_impact_frame, windup)
	_start_telegraph(center, center, radius, windup)

# fim do aviso: o golpe acerta (o quadro de impacto da animação começa agora)
func _on_telegraph_finished() -> void:
	var is_a := combo == Combo.WINDUP_A
	if not is_a and combo != Combo.WINDUP_B:
		_end_threat()
		return
	AreaStrike.spawn(self, _strike_center(is_a), \
			(strike_a_radius if is_a else strike_b_radius) * absf(global_scale.x), \
			strike_a_damage if is_a else strike_b_damage, \
			strike_a_knockback if is_a else strike_b_knockback, \
			strike_mask, _strike_dir, 0.0 if is_a else strike_b_stun)
	_end_threat()
	combo = Combo.RECOVER_A if is_a else Combo.RECOVER_B
	_combo_timer = _remaining_animation_time(strike_a_impact_frame if is_a else strike_b_impact_frame)

func _finish_combo() -> void:
	combo = Combo.NONE
	_cooldown_timer = attack_cooldown
	_reset_sprite()
	_exit_attack_state()

# onde o golpe acerta: à frente dos pés, na direção travada do combo
func _strike_center(is_a: bool) -> Vector2:
	var reach := strike_a_reach if is_a else strike_b_reach
	return global_position + _strike_dir * reach * absf(global_scale.x)

# Chamado pelo Enemy em stun, freeze e morte.
func _cancel_attack() -> void:
	super() # zera o lunge e o aviso
	if combo != Combo.NONE:
		combo = Combo.NONE
		_cooldown_timer = attack_cooldown
	_reset_sprite()

# ==============================================================================
# ESCUDO
# ==============================================================================
func _on_hit_blocked(_hit_dir: Vector2) -> void:
	_arc.flash()
	var parent := get_parent()
	if parent:
		SkillFX.burst(parent, _arc.global_position + facing * shield_radius, spark_color, 12, 220.0)

## O golpe vindo de from_pos bateria no escudo? (IA do lobo usa pra só morder pelas costas)
func is_shielded_from(from_pos: Vector2) -> bool:
	if _shield == null:
		return false
	if _shield.is_guarded():
		return true
	if not _shield.shield_enabled:
		return false
	# mesma conta do ShieldedHurtbox, com o facing atual (o do escudo é sincronizado no frame)
	var from_dir := global_position.direction_to(from_pos)
	return from_dir.dot(facing) >= cos(deg_to_rad(_shield.shield_arc_deg) * 0.5) - 0.0001

# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
# o sprite olha pro facing (que gira devagar), não pra direção do movimento.
# Golpe e dano recebido são ações travadas: o play_move espera elas terminarem
func _update_animation() -> void:
	if combo != Combo.NONE:
		return
	var moving := state == State.CHASE and move_velocity.length_squared() > 1.0
	sprite.update_facing(facing)
	sprite.play_move(moving)

# toca o golpe acelerado/desacelerado pra que o quadro de impacto comece no fim do aviso
func _play_strike_animation(action: String, impact_frame: int, windup: float) -> void:
	sprite.update_facing(_strike_dir)
	sprite.play_action(action, true)
	var frames := sprite.sprite_frames
	if frames == null or not frames.has_animation(sprite.animation) or windup <= 0.0:
		return
	var fps := frames.get_animation_speed(sprite.animation)
	if fps > 0.0 and impact_frame > 0:
		sprite.speed_scale = (impact_frame / fps) / windup

# quanto falta da animação do golpe a partir do quadro de impacto (o resto do golpe)
func _remaining_animation_time(impact_frame: int) -> float:
	var frames := sprite.sprite_frames
	if frames == null or not frames.has_animation(sprite.animation):
		return 0.0
	var fps := frames.get_animation_speed(sprite.animation) * sprite.speed_scale
	if fps <= 0.0:
		return 0.0
	var left := frames.get_frame_count(sprite.animation) - impact_frame
	return maxf(left, 0) / fps

func _reset_sprite() -> void:
	sprite.cancel_action()
	if state != State.FREEZE:
		sprite.speed_scale = 1.0

# dano que passou pelo escudo (ou o Pulso): tranco, se não estiver no meio do combo
func _on_health_changed(current: int, maximum: int) -> void:
	var hurt := current < _last_health
	super(current, maximum)
	if hurt and current > 0 and combo == Combo.NONE and state != State.DEAD and is_node_ready():
		sprite.update_facing(facing)
		sprite.play_action("hurt", true)
