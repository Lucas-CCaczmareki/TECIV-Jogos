extends Enemy
class_name Charger

# Investida (GDD 05, TDD 09): anda em zigue-zague (desviando de balas) e, com o alvo à vista,
# para, avisa ("!" e zona de perigo em linha) e dispara em linha reta. Na carga vira uma
# sombra e fica invulnerável. Bater na parede atordoa; bater em outro inimigo atordoa os dois.
# No jogador/lobo causa dano e empurrão (Hitbox de contato) e para.
# Stun/freeze durante o aviso ou a carga cancelam (o Restringir do lobo impede a investida).

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Zigue-zague")
## Desvio lateral (px) do caminho até o alvo
@export var zigzag_amplitude: float = 160.0
## Tempo (s) em cada lado
@export var zigzag_period: float = 0.6

@export_group("Investida")
## Distância (px) da carga
@export var charge_distance: float = 600.0
## Velocidade (px/s) durante a carga
@export var charge_speed: float = 900.0
## Só carrega com o alvo entre essas distâncias (px)
@export var charge_min_range: float = 160.0
@export var charge_max_range: float = 520.0
## Distância que tenta manter do alvo, em fração da charge_distance (0,5 = metade).
## Carregar de perto deixa ele parado no aviso, um alvo fácil
@export_range(0.1, 1.0) var keep_distance_ratio: float = 0.5
## Espera (s) entre uma investida e outra
@export var charge_cooldown: float = 2.5
## Tempo (s) parado depois da carga (sem bater em nada)
@export var charge_recovery: float = 0.4
## Stun (s) ao bater na parede
@export var wall_stun: float = 1.5
## Stun (s) nos dois ao bater em outro inimigo
@export var enemy_stun: float = 1.0
## Raio (px) da zona de perigo da carga (a IA do lobo esquiva dela)
@export var charge_danger_radius: float = 70.0

## Cor da faixa no chão que mostra o caminho da carga durante o aviso
@export var lane_color: Color = Color(1.0, 0.2, 0.15, 0.22)

@export_group("Sombra")
@export var shadow_color: Color = Color(0.12, 0.08, 0.22)
@export_range(0.0, 1.0) var shadow_fade: float = 0.35
@export_group("")

# ==============================================================================
# NÓS E ESTADO
# ==============================================================================
@onready var sprite: DirectionalSprite = $AnimatedSprite2D
@onready var hitbox: Hitbox = $Hitbox

var is_charging := false
var _charge_dir := Vector2.RIGHT
var _charge_left := 0.0
var _cooldown := 0.0
var _recovery := 0.0
var _zig_timer := 0.0
var _zig_side := 1.0
var _trail_timer := 0.0
var _lane: Line2D # faixa no chão durante o aviso (o caminho da carga)

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super()
	hitbox.disable()
	_zig_side = 1.0 if randf() < 0.5 else -1.0
	_lane = Line2D.new()
	Lighting.unshaded(_lane) # aviso: visível no escuro
	_lane.top_level = true # coordenadas globais (o inimigo tem escala)
	_lane.width = charge_danger_radius * 2.0
	_lane.default_color = lane_color
	_lane.z_index = -1
	_lane.visible = false
	add_child(_lane)

func _update_movement(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if is_charging:
		_check_charge_collisions() # colisões do movimento do frame anterior
	super(delta)
	if state == State.DEAD or state == State.STUN or state == State.FREEZE:
		_update_animation()
		return

	if is_charging:
		_update_charge(delta)
	elif is_telegraphing:
		move_velocity = Vector2.ZERO
		_tick_telegraph(delta)
	elif _recovery > 0.0:
		_recovery -= delta
		move_velocity = Vector2.ZERO
		if _recovery <= 0.0:
			_exit_attack_state()
	elif state == State.CHASE:
		_update_chase(delta)
	_update_animation()

# ==============================================================================
# PERSEGUIÇÃO (zigue-zague)
# ==============================================================================
func _update_chase(delta: float) -> void:
	_zig_timer -= delta
	if _zig_timer <= 0.0:
		_zig_timer = zigzag_period
		_zig_side = -_zig_side
		_has_path_target = false
	if _can_charge():
		_start_charge_telegraph()

# destino = ponto a keep_distance_ratio * charge_distance do alvo, do lado onde ele está,
# deslocado pro lado (alterna): de longe chega, de perto se afasta, no anel fica rodeando.
# Sem ver o alvo vai até ele (zigue-zague) pra achar a linha de visão
func _chase_destination() -> Vector2:
	var away := global_position - target.global_position
	var dir := away.normalized() if away.length() > 1.0 else Vector2.RIGHT
	var side := dir.orthogonal() * zigzag_amplitude * _zig_side
	if not _can_see(target):
		return target.global_position + side
	return target.global_position + dir * charge_distance * keep_distance_ratio + side

func _can_charge() -> bool:
	if _cooldown > 0.0 or not is_instance_valid(target):
		return false
	var dist := global_position.distance_to(target.global_position)
	return dist >= charge_min_range and dist <= charge_max_range and _can_see(target)

# ==============================================================================
# INVESTIDA
# ==============================================================================
# a direção trava no começo do aviso: dá pra sair da linha
func _start_charge_telegraph() -> void:
	move_velocity = Vector2.ZERO
	_charge_dir = global_position.direction_to(target.global_position)
	var from := global_position
	_start_telegraph(from, from + _charge_dir * charge_distance, charge_danger_radius)
	sprite.update_facing_horizontal(_charge_dir)
	var feet := _nav_anchor.global_position if _nav_anchor else from
	_lane.points = PackedVector2Array([feet, feet + _charge_dir * charge_distance])
	_lane.visible = true

func _on_telegraph_finished() -> void:
	_lane.visible = false
	if state != State.CHASE:
		_end_threat()
		return
	_enter_attack_state()
	is_charging = true
	_charge_left = charge_distance
	hitbox.enable()
	hurtbox.set_detectable(false) # sombra: invulnerável na carga
	fx.set_tint_color(shadow_color)
	fx.set_effect(CharacterFX.TINT, 0.85, 0.08)
	fx.set_effect(CharacterFX.FADE, shadow_fade, 0.08)

func _update_charge(delta: float) -> void:
	var step := charge_speed * delta
	_charge_left -= step
	move_velocity = _charge_dir * charge_speed
	_trail_timer -= delta
	if _trail_timer <= 0.0 and get_parent():
		_trail_timer = 0.05
		SkillFX.burst(get_parent(), global_position, Color(shadow_color, 0.8), 5, 60.0)
	if _charge_left <= 0.0:
		_end_charge()
		_recovery = charge_recovery

# o que a carga bateu no último movimento (move_and_slide do Character)
func _check_charge_collisions() -> void:
	for i in get_slide_collision_count():
		var collider := get_slide_collision(i).get_collider()
		if collider is Enemy:
			var other := collider as Enemy
			_end_charge()
			other.stun(enemy_stun)
			stun(enemy_stun)
			return
		if collider is Node and ((collider as Node).is_in_group("player") or (collider as Node).is_in_group("companion")):
			hitbox.hit_overlapping_areas(false) # garante o dano mesmo se encostou de lado (sem acertar 2x)
			_end_charge()
			_recovery = charge_recovery
			return
		# parede (ou qualquer obstáculo): atordoado
		_end_charge()
		stun(wall_stun)
		return

func _end_charge() -> void:
	if not is_charging:
		return
	is_charging = false
	_charge_left = 0.0
	move_velocity = Vector2.ZERO
	hitbox.disable()
	hurtbox.set_detectable(true)
	fx.set_effect(CharacterFX.TINT, 0.0, 0.15)
	fx.set_effect(CharacterFX.FADE, 0.0, 0.15)
	_end_threat()
	_cooldown = charge_cooldown

# stun, freeze e morte: cancela aviso e carga (stun() chama isso antes de mudar o estado)
func _cancel_attack() -> void:
	super()
	if _lane:
		_lane.visible = false
	_end_charge()
	_recovery = 0.0

# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
func _update_animation() -> void:
	var moving := move_velocity.length_squared() > 1.0 and state != State.DEAD
	# só tem sprites de lado (left/right): reto pra cima/baixo mantém o último lado
	if is_charging or is_telegraphing:
		sprite.update_facing_horizontal(_charge_dir)
	elif moving:
		sprite.update_facing_horizontal(move_velocity)
	else:
		sprite.update_facing_horizontal(Vector2.ZERO) # parado: mantém o lado (ou começa na esquerda)
	sprite.play_move(moving) # sem animação de corrida no placeholder
