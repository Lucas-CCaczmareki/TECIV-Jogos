extends RangedEnemy
class_name SoldierB

# Soldado B (GDD 05, TDD 09): variante do soldado com arma de fogo (Revolver ou SMG, as
# mesmas cenas do jogador). Prefere ficar à distância: vai pra um ponto com linha de visão,
# avisa ("!") e atira uma rajada. Depois de algumas rajadas, ou quando leva tiro, corre pra
# uma cobertura (ponto sem linha de visão do alvo), recarrega lá e volta a atirar.
# Cobertura: prefere Marker2D do grupo "cover_point" da chunk; sem eles, procura na malha.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Tiro")
## Tiros por rajada (Revolver 2, SMG 5)
@export var burst_count: int = 2
## Rajadas até ir pra cobertura
@export var bursts_before_cover: int = 2
## Espera (s) depois de uma rajada antes do aviso da próxima (soma com o telegraph_time).
## 0 = começa o aviso assim que a arma deixa
@export var burst_interval: float = 0.0
## Raio (px) da zona de perigo do disparo (a IA do lobo esquiva dela)
@export var shot_danger_radius: float = 40.0

@export_group("Cobertura")
## Até que distância (px) dele procura cobertura
@export var cover_search_radius: float = 640.0
## Tempo (s) parado na cobertura antes de voltar a atirar
@export var cover_wait: float = 2.0
## Depois de ir pra cobertura por levar dano, espera isso (s) antes de fugir de novo por dano
@export var hit_cover_cooldown: float = 4.0
@export_group("")

# ==============================================================================
# ESTADO
# ==============================================================================
enum Mode { ENGAGE, COVER }
var mode: Mode = Mode.ENGAGE

var _burst_left := 0 # tiros que faltam na rajada atual
var _bursts_done := 0
var _cover_timer := 0.0 # tempo restante parado na cobertura
var _at_cover := false
var _hit_cover_timer := 0.0
var _engage_retry := 0.0 # espera entre buscas de ponto de tiro (sem achar nenhum)
var _burst_wait := 0.0 # tempo restante até poder começar a próxima rajada (burst_interval)

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _update_movement(delta: float) -> void:
	_hit_cover_timer = maxf(_hit_cover_timer - delta, 0.0)
	_engage_retry = maxf(_engage_retry - delta, 0.0)
	_burst_wait = maxf(_burst_wait - delta, 0.0)
	super(delta) # Enemy: alvo, percepção, stun/freeze (e a perseguição padrão, que é trocada abaixo)

	if state == State.DEAD or state == State.STUN or state == State.FREEZE:
		_update_animation()
		return
	if state == State.IDLE:
		_reset_tactics()
		_update_animation()
		return

	_aim_at_target()

	if is_telegraphing:
		move_velocity = Vector2.ZERO
		_tick_telegraph(delta)
	elif _burst_left > 0:
		_fire_burst()
	elif mode == Mode.COVER:
		_update_cover(delta)
	else:
		_update_engage(delta)

	_update_animation()

# ==============================================================================
# ATIRAR (modo ENGAGE)
# ==============================================================================
func _update_engage(delta: float) -> void:
	if not is_instance_valid(target):
		return
	var dist := global_position.distance_to(target.global_position)
	var too_close := dist < preferred_min * 0.6

	if _can_shoot_target() and not too_close and not _has_spot():
		move_velocity = Vector2.ZERO
		if weapon.ammo <= 0:
			_go_cover() # sem bala: recarrega na cobertura
		elif weapon._can_atk() and _burst_wait <= 0.0:
			_telegraph_shot(shot_danger_radius, -1.0, _bullet_speed())
		return

	if not _has_spot() and _engage_retry <= 0.0:
		var spot := _find_spot(target.global_position, preferred_min, preferred_max, true)
		if spot.is_finite():
			_go_to_spot(spot)
		else:
			_engage_retry = 0.5
	if _has_spot():
		_move_to_spot(delta)
	elif not too_close:
		_move_toward(_chase_destination()) # sem ponto bom: chega mais perto pelo caminho
	else:
		move_velocity = Vector2.ZERO

# fim do aviso: começa a rajada (estado ATTACK enquanto atira)
func _on_telegraph_finished() -> void:
	if state != State.CHASE or weapon == null:
		_end_threat()
		return
	_burst_left = maxi(burst_count, 1)
	_enter_attack_state()
	_fire_burst()

func _fire_burst() -> void:
	move_velocity = Vector2.ZERO
	if weapon.ammo <= 0:
		_finish_burst()
		return
	if weapon._can_atk():
		weapon.try_attack()
		_burst_left -= 1
		if _burst_left <= 0:
			_finish_burst()

func _finish_burst() -> void:
	_burst_left = 0
	_burst_wait = burst_interval
	_end_threat()
	_exit_attack_state()
	_bursts_done += 1
	if _bursts_done >= bursts_before_cover or weapon.ammo <= 0:
		_go_cover()

func _bullet_speed() -> float:
	var bullet := weapon.atk_scene.get_state() if weapon and weapon.atk_scene else null
	if bullet:
		for i in bullet.get_node_property_count(0):
			if bullet.get_node_property_name(0, i) == &"speed":
				return float(bullet.get_node_property_value(0, i))
	return 800.0

# ==============================================================================
# COBERTURA (modo COVER)
# ==============================================================================
func _go_cover() -> void:
	mode = Mode.COVER
	_at_cover = false
	_bursts_done = 0
	_clear_spot()
	if is_instance_valid(target):
		var spot := _find_cover()
		if spot.is_finite():
			_go_to_spot(spot)
			return
	_arrive_cover() # sem cobertura: recarrega onde está

func _find_cover() -> Vector2:
	var center := target.global_position
	var offset := _body_offset()
	var map := nav_agent.get_navigation_map()
	# 1) pontos marcados no mapa
	var best := Vector2.INF
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("cover_point"):
		var marker := node as Node2D
		if marker == null:
			continue
		var point := NavigationServer2D.map_get_closest_point(map, marker.global_position)
		var d := _feet().distance_to(point)
		if d <= cover_search_radius and d < best_dist and not _line_clear(point + offset, center):
			best = point
			best_dist = d
	if best.is_finite():
		return best
	# 2) procura na malha: em volta dele, sem linha de visão do alvo e sem chegar perto demais dele
	var spot := _find_spot(_feet(), 60.0, cover_search_radius, false, center)
	if spot.is_finite() and (spot + offset).distance_to(center) < preferred_min * 0.5:
		return Vector2.INF
	return spot

func _update_cover(delta: float) -> void:
	if not _at_cover:
		if _move_to_spot(delta):
			_arrive_cover()
		return
	move_velocity = Vector2.ZERO
	if weapon.ammo < weapon.get_capacity():
		weapon.try_reload()
	_cover_timer -= delta
	if _cover_timer <= 0.0 and not weapon.blocked_by_reload:
		mode = Mode.ENGAGE
		_clear_spot()

func _arrive_cover() -> void:
	_at_cover = true
	_cover_timer = cover_wait
	move_velocity = Vector2.ZERO

# ==============================================================================
# DANO E INTERRUPÇÕES
# ==============================================================================
# levar tiro no meio do caminho faz ir pra cobertura (com intervalo, pra não ficar só fugindo)
func take_damage(amount: int) -> void:
	super(amount)
	if state != State.DEAD and mode == Mode.ENGAGE and _burst_left == 0 and not is_telegraphing \
			and _hit_cover_timer <= 0.0 and health.health > 0:
		_hit_cover_timer = hit_cover_cooldown
		_go_cover()

func _cancel_attack() -> void:
	super()
	_burst_left = 0
	_reset_lunge()

func _reset_tactics() -> void:
	mode = Mode.ENGAGE
	_burst_left = 0
	_bursts_done = 0
	_at_cover = false
	_clear_spot()

# ==============================================================================
# ANIMAÇÃO
# ==============================================================================
# querendo atirar (ENGAGE, aviso ou rajada) o corpo olha pra onde a arma aponta, mesmo
# andando (anda de lado/de costas, como o Player com o mouse). Indo pra cobertura, olha
# pra onde anda (base)
func _update_animation() -> void:
	var aiming := mode == Mode.ENGAGE or is_telegraphing or _burst_left > 0
	if not aiming or state == State.IDLE or state == State.DEAD or not is_instance_valid(target):
		super()
		return
	sprite.update_facing(target.global_position - global_position)
	sprite.play_move(move_velocity.length_squared() > 1.0)
