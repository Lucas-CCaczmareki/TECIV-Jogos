extends RangedEnemy
class_name SniperEnemy

# Sniper inimigo (GDD 05, TDD 09): fica longe, de preferência em cantos com linha de visão,
# e semi-transparente até atirar. Mira com uma linha que segue o alvo (track_time) e trava no
# fim (lock_time, outra cor): é o aviso do tiro, dá pra sair da linha. Atira o Laser da Sniper
# (mesma classe do jogador), fica visível por um tempo e troca de posição.
# Levar dano também revela. Stun/freeze durante a mira cancelam o tiro.
# O Laser ricocheteia nas paredes: a linha de mira e a zona de perigo mostram o caminho inteiro,
# e sem visão do alvo ele procura um tiro de tabela (um ricochete que passa pelo alvo).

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

@export_group("Ricochete")
## Sem visão do alvo, procura um ângulo em que o tiro ricocheteia e passa pelo alvo
@export var use_bank_shots: bool = true
## Ângulos testados na busca do tiro de tabela (volta inteira)
@export var bank_shot_samples: int = 120
## O caminho tem que passar a menos disso (px) do centro do alvo
@export var bank_shot_tolerance: float = 26.0
## Refaz a busca a cada tanto (s) (o alvo anda)
@export var bank_shot_recheck: float = 0.3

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
var _aim_dir := Vector2.ZERO # direção do tiro (direto ou de tabela)
var _locked_path := PackedVector2Array() # caminho do tiro travado (com ricochetes)
var _bank_dir := Vector2.ZERO # último tiro de tabela achado
var _bank_timer := 0.0
var _laser := {} # max_range / max_bounces / bounce_mask do Laser da arma

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super()
	_aim_line = Line2D.new()
	Lighting.unshaded(_aim_line) # aviso: visível no escuro
	_aim_line.top_level = true # pontos em coordenada global (o inimigo tem escala)
	_aim_line.z_index = 15
	_aim_line.visible = false
	add_child(_aim_line)
	_set_hidden(true, 0.0)

func _update_movement(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_search_retry = maxf(_search_retry - delta, 0.0)
	_bank_timer = maxf(_bank_timer - delta, 0.0)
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
	if is_riding_platform(): # vai junto com a plataforma: não anda (cairia), só mira de onde está
		move_velocity = Vector2.ZERO
		_clear_spot()
		var dir := _pick_shot_dir()
		if dir != Vector2.ZERO:
			_aim_dir = dir
			_aim_weapon(dir)
			if _cooldown <= 0.0:
				_start_aim()
		return
	var too_close := global_position.distance_to(target.global_position) < flee_distance
	if _has_spot():
		_move_to_spot(delta)
		return
	var shot_dir := Vector2.ZERO if too_close else _pick_shot_dir()
	if shot_dir != Vector2.ZERO:
		move_velocity = Vector2.ZERO
		_aim_dir = shot_dir
		_aim_weapon(shot_dir)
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
		var dir := _pick_shot_dir() if is_instance_valid(target) else Vector2.ZERO
		if dir == Vector2.ZERO:
			_stop_aim() # sem tiro (nem direto nem de tabela): procura outra posição
			_cooldown = 0.5
			return
		_aim_dir = dir
		_aim_weapon(dir)
		_aim_line.points = _shot_path(dir)
		if _aim_timer <= 0.0:
			_lock()
	elif aim == Aim.LOCK:
		weapon_manager.aim_at(_locked_point)
		_aim_line.points = _locked_path
		_tick_telegraph(delta) # dispara em _on_telegraph_finished

func _lock() -> void:
	aim = Aim.LOCK
	_locked_point = _aim_point(_aim_dir) # trava a direção
	_locked_path = _shot_path(_aim_dir)
	_aim_line.default_color = lock_color
	_aim_line.width = lock_width
	_enter_attack_state()
	# a zona de perigo é o caminho inteiro do laser, com os ricochetes
	_start_telegraph_path(_locked_path, shot_danger_radius, lock_time)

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

# ==============================================================================
# CAMINHO DO TIRO (ricochete) E TIRO DE TABELA
# ==============================================================================
## Direção do tiro: direto com o alvo à vista e na faixa; senão um tiro de tabela; ZERO = sem tiro
func _pick_shot_dir() -> Vector2:
	if not is_instance_valid(target) or weapon == null:
		return Vector2.ZERO
	if _can_shoot_target():
		return _muzzle().direction_to(target.global_position)
	if not use_bank_shots:
		return Vector2.ZERO
	# o último achado ainda passa pelo alvo: mantém (sem refazer a busca)
	if _bank_dir != Vector2.ZERO and _bank_timer > 0.0 and _path_miss(_shot_path(_bank_dir)) <= bank_shot_tolerance:
		return _bank_dir
	if _bank_timer > 0.0:
		return Vector2.ZERO if _bank_dir == Vector2.ZERO else _bank_dir
	_bank_timer = bank_shot_recheck
	_bank_dir = _find_bank_shot()
	return _bank_dir

# testa ângulos em volta; fica com o que passa mais perto do alvo depois de ricochetear e refina
func _find_bank_shot() -> Vector2:
	var best_angle := 0.0
	var best_miss := INF
	var samples := maxi(bank_shot_samples, 8)
	var jitter := randf() * TAU / samples
	for k in samples:
		var angle := TAU * k / samples + jitter
		var miss := _path_miss(_shot_path(Vector2.RIGHT.rotated(angle)), true)
		if miss < best_miss:
			best_miss = miss
			best_angle = angle
	if best_miss == INF:
		return Vector2.ZERO
	# refina em volta do melhor (passos de meio intervalo)
	var step := TAU / samples * 0.5
	for i in 4:
		for side: float in [-1.0, 1.0]:
			var angle := best_angle + step * side
			var miss := _path_miss(_shot_path(Vector2.RIGHT.rotated(angle)), true)
			if miss < best_miss:
				best_miss = miss
				best_angle = angle
		step *= 0.5
	return Vector2.RIGHT.rotated(best_angle) if best_miss <= bank_shot_tolerance else Vector2.ZERO

## Menor distância (px) do caminho até o centro do alvo. only_after_bounce: ignora o 1º trecho
## (tiro de tabela de verdade: o direto já foi testado com a visão)
func _path_miss(path: PackedVector2Array, only_after_bounce := false) -> float:
	if not is_instance_valid(target):
		return INF
	var best := INF
	var start := 1 if only_after_bounce else 0
	for i in range(start, path.size() - 1):
		var closest := Geometry2D.get_closest_point_to_segment(target.global_position, path[i], path[i + 1])
		best = minf(best, closest.distance_to(target.global_position))
	return best

## Caminho do Laser da arma saindo do cano na direção dir (mesmo cálculo do tiro)
func _shot_path(dir: Vector2) -> PackedVector2Array:
	if _laser.is_empty():
		_laser = {"max_range": 1200.0, "max_bounces": 2, "bounce_mask": 1}
		var state := weapon.atk_scene.get_state() if weapon and weapon.atk_scene else null
		if state:
			for i in state.get_node_property_count(0):
				var key := String(state.get_node_property_name(0, i))
				if _laser.has(key):
					_laser[key] = state.get_node_property_value(0, i)
	return Laser.trace_path(get_world_2d().direct_space_state, _muzzle(), dir, float(_laser["max_range"]), int(_laser["max_bounces"]), int(_laser["bounce_mask"]), Laser.low_obstacle_rids(get_tree()))

# ponto bem longe na direção dir a partir do pivô da arma: o pivô gira exatamente pra dir
func _aim_point(dir: Vector2) -> Vector2:
	var pivot: Node2D = weapon_manager.weapon_pivot if weapon_manager.weapon_pivot else weapon_manager
	return pivot.global_position + dir * 100000.0

func _aim_weapon(dir: Vector2) -> void:
	weapon_manager.aim_at(_aim_point(dir))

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
