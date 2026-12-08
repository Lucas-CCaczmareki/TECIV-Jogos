extends RangedEnemy
class_name SniperEnemy

# Sniper inimigo (GDD 05, TDD 09): fica longe, de preferência em cantos com linha de visão,
# e semi-transparente até atirar. Mira com uma linha que segue o alvo (track_time) e trava no
# fim (lock_time, outra cor): é o aviso do tiro, dá pra sair da linha. Atira o Laser da Sniper
# (mesma classe do jogador), fica visível por um tempo e troca de posição.
# Levar dano também revela. Stun/freeze durante a mira cancelam o tiro.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export_group("Mira")
## Tempo (s) em que a linha de mira segue o alvo
@export var track_time: float = 0.75
## Tempo (s) com a mira travada antes do tiro (é o aviso: dá pra sair da linha)
@export var lock_time: float = 0.25
## Espera (s) entre um tiro e a próxima mira
@export var shot_cooldown: float = 3.0
## Raio (px) da zona de perigo do laser (a IA do lobo esquiva dela)
@export var shot_danger_radius: float = 26.0
@export var track_color: Color = Color(1.0, 0.25, 0.2, 0.35)
@export var lock_color: Color = Color(1.0, 0.1, 0.1, 0.95)
@export var track_width: float = 2.0
@export var lock_width: float = 5.0

@export_group("Visibilidade")
## Quanto some quando escondido (0 = visível, 1 = invisível). 0,65 = 35% de opacidade
@export_range(0.0, 1.0) var hidden_fade: float = 0.65
## Tempo (s) visível depois de atirar ou de levar dano
@export var reveal_time: float = 2.0

@export_group("Posição")
## Peso pra preferir pontos com parede em volta (cantos)
@export var corner_weight: float = 220.0
## Alvo mais perto que isso (px): foge pra outra posição
@export var flee_distance: float = 420.0
## Depois do tiro só troca de posição se o alvo estiver mais perto que isso (px).
## Mais longe: fica onde está e atira de novo
@export var reposition_distance: float = 700.0
## Folga (px) pra rota de reposicionamento: nenhum ponto dela pode ficar mais perto do alvo
## do que o sniper já está, menos essa folga (não anda em direção ao alvo)
@export var approach_tolerance: float = 30.0
@export_group("")

# ==============================================================================
# ESTADO
# ==============================================================================
enum Aim { NONE, TRACK, LOCK }
var aim: Aim = Aim.NONE

var _aim_timer := 0.0
var _locked_point := Vector2.ZERO # pra onde o tiro vai (longe, na direção travada)
var _cooldown := 0.0
var _reveal_timer := 0.0
var _search_retry := 0.0
var _aim_line: Line2D

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super()
	_aim_line = Line2D.new()
	_aim_line.top_level = true # pontos em coordenada global (o inimigo tem escala)
	_aim_line.z_index = 15
	_aim_line.visible = false
	add_child(_aim_line)
	_set_hidden(true, 0.0)

func _update_movement(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_search_retry = maxf(_search_retry - delta, 0.0)
	if _reveal_timer > 0.0:
		_reveal_timer -= delta
		if _reveal_timer <= 0.0:
			_set_hidden(true)
	super(delta)

	if state == State.DEAD or state == State.STUN or state == State.FREEZE:
		_update_animation()
		return
	if state == State.IDLE:
		_stop_aim()
		_clear_spot()
		_update_animation()
		return

	if aim != Aim.NONE:
		_update_aim(delta)
	else:
		_update_position(delta)
	_update_animation()

# ==============================================================================
# POSIÇÃO
# ==============================================================================
func _update_position(delta: float) -> void:
	if not is_instance_valid(target):
		return
	var too_close := global_position.distance_to(target.global_position) < flee_distance
	if _has_spot():
		_move_to_spot(delta)
		return
	if not too_close and _can_shoot_target():
		move_velocity = Vector2.ZERO
		_aim_at_target()
		if _cooldown <= 0.0:
			_start_aim()
		return
	# sem tiro daqui (ou perto demais): procura outra posição
	if _search_retry <= 0.0:
		var spot := _find_spot(target.global_position, preferred_min, preferred_max, true)
		if spot.is_finite():
			_go_to_spot(spot)
		else:
			_search_retry = 0.5
	if not _has_spot():
		if too_close:
			# sem posição boa e perto demais: recua (vira a posição, pra rota não brigar com a da base)
			var map := nav_agent.get_navigation_map()
			_go_to_spot(NavigationServer2D.map_get_closest_point(map, _feet() + target.global_position.direction_to(global_position) * 250.0))
			_move_to_spot(delta)
		else:
			_move_toward(target.global_position) # sem ponto com visão: chega mais perto

# a rota até a posição nova não pode chegar mais perto do alvo do que ele já está
func _accept_path(path: PackedVector2Array, center: Vector2) -> bool:
	var limit := _feet().distance_to(center) - approach_tolerance
	for i in range(1, path.size()):
		var closest := Geometry2D.get_closest_point_to_segment(center, path[i - 1], path[i])
		if closest.distance_to(center) < limit:
			return false
	return true

# cantos: conta paredes em volta do ponto; e longe do alvo é melhor
func _score_spot(point: Vector2, center: Vector2) -> float:
	var walls := 0
	var body := point + _body_offset()
	for k in 8:
		if not _line_clear(body, body + Vector2.RIGHT.rotated(TAU * k / 8.0) * 140.0):
			walls += 1
	return walls * corner_weight + body.distance_to(center) * 0.3 - _feet().distance_to(point) * 0.5

# ==============================================================================
# MIRA E TIRO
# ==============================================================================
func _start_aim() -> void:
	aim = Aim.TRACK
	_aim_timer = track_time
	_aim_line.visible = true
	_aim_line.default_color = track_color
	_aim_line.width = track_width

func _update_aim(delta: float) -> void:
	move_velocity = Vector2.ZERO
	_aim_timer -= delta
	if aim == Aim.TRACK:
		if not is_instance_valid(target) or not _can_see(target):
			_stop_aim() # perdeu a visão: procura outra posição
			_cooldown = 0.5
			return
		_aim_at_target()
		_draw_aim(target.global_position)
		if _aim_timer <= 0.0:
			_lock()
	elif aim == Aim.LOCK:
		weapon_manager.aim_at(_locked_point)
		_draw_aim(_locked_point)
		_tick_telegraph(delta) # dispara em _on_telegraph_finished

func _lock() -> void:
	aim = Aim.LOCK
	var from := _muzzle()
	var dir := from.direction_to(target.global_position)
	_locked_point = from + dir * 1200.0 # alcance do Laser (max_range)
	_aim_line.default_color = lock_color
	_aim_line.width = lock_width
	_enter_attack_state()
	# a zona de perigo vai até a parede (o laser para nela)
	var end := _locked_point
	var hit := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, _locked_point, vision_ray.collision_mask))
	if not hit.is_empty():
		end = hit["position"]
	_start_telegraph(from, end, shot_danger_radius, lock_time)

func _on_telegraph_finished() -> void:
	if aim != Aim.LOCK or weapon == null:
		_end_threat()
		return
	weapon_manager.aim_at(_locked_point)
	weapon.aim_at(_locked_point)
	weapon.refill() # o sniper inimigo não recarrega: o intervalo é o shot_cooldown
	weapon.try_attack()
	_end_threat.call_deferred() # o laser liga por ~0,1 s
	_stop_aim()
	_exit_attack_state()
	_cooldown = shot_cooldown
	_reveal(reveal_time)
	# troca de posição depois de atirar, só se o alvo já chegou perto (longe: fica e atira de novo)
	if is_instance_valid(target) and global_position.distance_to(target.global_position) < reposition_distance:
		var spot := _find_spot(target.global_position, preferred_min, preferred_max, true)
		if spot.is_finite():
			_go_to_spot(spot)

func _draw_aim(point: Vector2) -> void:
	var from := _muzzle()
	var to := point
	var hit := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + from.direction_to(point) * 1200.0, vision_ray.collision_mask))
	to = hit["position"] if not hit.is_empty() else from + from.direction_to(point) * 1200.0
	_aim_line.points = PackedVector2Array([from, to])

func _stop_aim() -> void:
	aim = Aim.NONE
	_aim_timer = 0.0
	if _aim_line:
		_aim_line.visible = false

# ==============================================================================
# VISIBILIDADE
# ==============================================================================
func _set_hidden(value: bool, fade_time := 0.3) -> void:
	fx.set_effect(CharacterFX.FADE, hidden_fade if value else 0.0, fade_time)
	if health_bar:
		health_bar.modulate.a = 1.0 - hidden_fade if value else 1.0
	# o rifle some junto com o corpo (senão fica flutuando visível)
	if is_instance_valid(weapon):
		var tween := weapon.create_tween()
		tween.tween_property(weapon, "modulate:a", 1.0 - hidden_fade if value else 1.0, fade_time)

func _reveal(duration: float) -> void:
	_reveal_timer = maxf(_reveal_timer, duration)
	_set_hidden(false, 0.1)

func is_revealed() -> bool:
	return _reveal_timer > 0.0

# ==============================================================================
# DANO E INTERRUPÇÕES
# ==============================================================================
func take_damage(amount: int) -> void:
	super(amount)
	if health.health > 0:
		_reveal(reveal_time)

func _cancel_attack() -> void:
	super()
	_stop_aim()

func _on_died() -> void:
	_stop_aim()
	super()
