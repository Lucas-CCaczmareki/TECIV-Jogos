extends Enemy
class_name Tank

# Tank (GDD 05, TDD 09): lento e muito resistente, com escudo frontal que bloqueia tiro,
# golpe e mordida que chegam pela frente (ShieldedHurtbox). Só leva dano pelas costas.
# Gira devagar pra encarar o alvo: o lobo atraindo ele (Atrair) expõe as costas pro jogador.
# O golpe só sai com o alvo na frente.
# O Pulso temporal (Character.take_damage direto) ignora o escudo.
# Sem arma (como o Slime): a cada ataque sorteia soco (A) ou pancada no chão (B), cada um com
# aviso. O golpe é uma AtkScene criada pelo próprio Tank: o slash da espada no soco e a onda
# no chão do martelo na pancada; a animação do corpo é acelerada pra que o quadro de impacto caia
# junto com o primeiro quadro de dano do efeito.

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

@export_group("Ataque")
## Ataca com o alvo até essa distância (px do sprite, multiplicado pela escala)
@export var attack_range: float = 40.0
## Chance (0 a 1) de sortear a pancada (B) em vez do soco (A)
@export_range(0.0, 1.0) var slam_chance: float = 0.5
## Golpe A (soco): o aviso é o telegraph_time. Distância e raio em px do sprite
@export var strike_a_reach: float = 30.0
@export var strike_a_radius: float = 18.0
@export var strike_a_damage: float = 25.0
@export var strike_a_knockback: float = 300.0
## AtkScene e animação do soco (o slash da espada)
@export var strike_a_scene: PackedScene = preload("res://scenes/combat/attacks/Slash.tscn")
@export var strike_a_effect: StringName = &"slash_1"
## Altura (px do sprite) do swing acima dos pés, na altura do punho (só o soco)
@export var strike_a_height: float = 16.0
## Golpe B (pancada no chão)
@export var strike_b_windup: float = 0.6
@export var strike_b_reach: float = 40.0
@export var strike_b_radius: float = 26.0
@export var strike_b_damage: float = 30.0
@export var strike_b_knockback: float = 450.0
## AtkScene e animação da pancada (a onda no chão do martelo)
@export var strike_b_scene: PackedScene = preload("res://scenes/combat/attacks/Impact.tscn")
@export var strike_b_effect: StringName = &"impact_2"
## Tamanho do efeito em relação à área de dano (a hitbox encolhe na mesma proporção:
## o alcance do golpe não muda, só o visual)
@export var effect_visual_mult: float = 2.0
## Stun (s) da pancada em quem é atingido (0 = sem stun)
@export var strike_b_stun: float = 0.0
## Tempo (s) depois de um golpe antes de poder atacar de novo
@export var attack_cooldown: float = 1.5
## Camadas que os golpes acertam (hurtbox do player e do lobo)
@export_flags_2d_physics var strike_mask: int = 512 | 1024

@export_group("Animação")
## Quadro (0 = primeiro) em que o golpe acerta, em attack_a_* e attack_b_*
@export var strike_a_impact_frame: int = 4
@export var strike_b_impact_frame: int = 5
## Andando, só usa os sprites de cima/baixo se o movimento for mais vertical que isso
## (componente y da direção normalizada); senão fica nos de lado
@export_range(0.0, 1.0) var vertical_sprite_threshold: float = 0.85
@export_group("")

# ==============================================================================
# ESTADO
# ==============================================================================
var facing := Vector2.LEFT
var _arc: ShieldArc
@onready var _shield := hurtbox as ShieldedHurtbox
@onready var sprite: DirectionalSprite = $AnimatedSprite2D

# etapa do golpe: aviso (WINDUP) e resto da animação depois do impacto (RECOVER)
enum Strike { NONE, WINDUP, RECOVER }
var strike := Strike.NONE
var strike_is_slam := false # golpe atual: false = soco (A), true = pancada (B)
var _strike_timer := 0.0 # tempo que falta da animação depois do impacto (RECOVER)
var _cooldown_timer := 0.0
var _strike_dir := Vector2.LEFT # direção travada do golpe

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
		_update_strike(delta)
	_sync_shield()
	_update_animation()

# gira o facing em direção ao alvo, no máximo turn_speed por segundo (parado no stun/freeze)
func _turn(delta: float) -> void:
	if state == State.DEAD or state == State.STUN or state == State.FREEZE:
		return
	if strike != Strike.NONE:
		return # no meio do golpe o corpo (e o escudo) fica travado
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

# Fluxo: CHASE com o alvo no alcance → sorteia soco ou pancada → aviso (WINDUP) → o efeito
# do golpe nasce → resto da animação (RECOVER) → volta ao CHASE com recarga
func _update_strike(delta: float) -> void:
	match strike:
		Strike.NONE:
			if state == State.CHASE and _cooldown_timer <= 0.0 and _has_target_in_attack_range():
				_start_strike(randf() < slam_chance)
		Strike.WINDUP:
			_tick_telegraph(delta) # no fim chama _on_telegraph_finished
		Strike.RECOVER:
			_strike_timer -= delta
			if _strike_timer <= 0.0:
				_finish_strike()

# começa o aviso do golpe e a animação dele, no ritmo do aviso. O efeito nasce um pouco antes
# do impacto (effect_delay = até o primeiro quadro de dano dele): o "!" dura o aviso menos isso
# e a zona de perigo vai até o dano
func _start_strike(slam: bool) -> void:
	_enter_attack_state() # parado no ATTACK até o fim do golpe
	if state != State.ATTACK:
		return
	strike = Strike.WINDUP
	strike_is_slam = slam
	_strike_dir = facing
	var windup := strike_b_windup if slam else telegraph_time
	var effect_delay := minf(_effect_hit_delay(), windup)
	var center := _strike_center()
	_play_strike_animation("attack_b" if slam else "attack_a", \
			strike_b_impact_frame if slam else strike_a_impact_frame, windup)
	_start_telegraph(center, center, _strike_radius(), windup - effect_delay, effect_delay)

# fim do aviso: o efeito do golpe nasce (o dano liga no quadro de impacto do corpo)
func _on_telegraph_finished() -> void:
	if strike != Strike.WINDUP:
		_end_threat()
		return
	_spawn_strike_effect()
	_end_threat.call_deferred() # o Events já avisou a duração até o dano
	strike = Strike.RECOVER
	var impact := strike_b_impact_frame if strike_is_slam else strike_a_impact_frame
	_strike_timer = minf(_effect_hit_delay(), telegraph_time if not strike_is_slam else strike_b_windup) \
			+ _remaining_animation_time(impact)

func _finish_strike() -> void:
	strike = Strike.NONE
	_cooldown_timer = attack_cooldown
	_reset_sprite()
	_exit_attack_state()

# cria a AtkScene do golpe (slash ou onda no chão), escalada pro raio do golpe
func _spawn_strike_effect() -> void:
	var scene := strike_b_scene if strike_is_slam else strike_a_scene
	if scene == null:
		return
	var effect := scene.instantiate() as AtkScene
	if effect == null:
		push_error("Tank: a cena do golpe precisa herdar de AtkScene.")
		return
	effect.set_damage(strike_b_damage if strike_is_slam else strike_a_damage)
	effect.set_knockback_force(strike_b_knockback if strike_is_slam else strike_a_knockback)
	effect.set_stun_duration(strike_b_stun if strike_is_slam else 0.0)
	effect.set_target_mask(strike_mask)
	var parent := get_tree().get_first_node_in_group("projectiles")
	if parent == null:
		parent = get_parent()
	parent.add_child(effect)
	effect.global_position = _strike_center()
	if not strike_is_slam:
		effect.global_position.y -= strike_a_height * absf(global_scale.y) # swing no punho
	effect.global_rotation = _strike_dir.angle()
	var mult := maxf(effect_visual_mult, 0.01)
	effect.global_scale = Vector2.ONE * (_strike_radius() / maxf(_effect_shape_radius(effect), 1.0)) * mult
	var shape_node := effect.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if shape_node:
		shape_node.scale /= mult # a área de dano continua com o raio do golpe
	effect.direction = _strike_dir # o empurrão vai pra onde o golpe foi
	var anim := effect.get_node_or_null("Area2D/AnimatedSprite2D") as AnimatedSprite2D
	if anim:
		anim.play(strike_b_effect if strike_is_slam else strike_a_effect)

# raio da área de dano da AtkScene sem escala (pra escalar o efeito até o raio do golpe)
func _effect_shape_radius(effect: Node) -> float:
	var shape_node := effect.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if shape_node == null or shape_node.shape == null:
		return 1.0
	var size := shape_node.shape.get_rect().size * shape_node.scale.abs()
	return maxf(size.x, size.y) * 0.5 # o slash é um retângulo atravessado: usa o lado maior

# tempo entre o efeito nascer e o dano ligar (first_hit_frame / fps da animação do efeito),
# do golpe atual. Lido da cena uma vez por golpe (instancia sem pôr na árvore e libera)
var _effect_delay_cache := {}
func _effect_hit_delay() -> float:
	if _effect_delay_cache.has(strike_is_slam):
		return _effect_delay_cache[strike_is_slam]
	var delay := 0.0
	var scene := strike_b_scene if strike_is_slam else strike_a_scene
	var anim_name := strike_b_effect if strike_is_slam else strike_a_effect
	if scene:
		var instance := scene.instantiate()
		var anim := instance.get_node_or_null("Area2D/AnimatedSprite2D") as AnimatedSprite2D
		var first_frame = instance.get("first_hit_frame")
		if anim and anim.sprite_frames and first_frame is int and anim.sprite_frames.has_animation(anim_name):
			var fps := anim.sprite_frames.get_animation_speed(anim_name)
			if fps > 0.0:
				delay = first_frame / fps
		instance.free()
	_effect_delay_cache[strike_is_slam] = delay
	return delay

# onde o golpe acerta: à frente dos pés, na direção travada
func _strike_center() -> Vector2:
	var reach := strike_b_reach if strike_is_slam else strike_a_reach
	return global_position + _strike_dir * reach * absf(global_scale.x)

func _strike_radius() -> float:
	return (strike_b_radius if strike_is_slam else strike_a_radius) * absf(global_scale.x)

# Chamado pelo Enemy em stun, freeze e morte.
func _cancel_attack() -> void:
	super() # zera o lunge e o aviso
	if strike != Strike.NONE:
		strike = Strike.NONE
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
	if strike != Strike.NONE:
		return
	var moving := state == State.CHASE and move_velocity.length_squared() > 1.0
	if moving:
		# andando prefere os sprites de lado: cima/baixo só bem na vertical
		sprite.update_facing_lateral(facing, sqrt(1.0 - vertical_sprite_threshold * vertical_sprite_threshold))
	else:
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

# dano que passou pelo escudo (ou o Pulso): tranco, se não estiver no meio de um golpe
func _on_health_changed(current: int, maximum: int) -> void:
	var hurt := current < _last_health
	super(current, maximum)
	if hurt and current > 0 and strike == Strike.NONE and state != State.DEAD and is_node_ready():
		sprite.update_facing(facing)
		sprite.play_action("hurt", true)
