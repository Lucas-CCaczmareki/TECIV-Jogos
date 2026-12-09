extends Character
class_name Enemy

# ==============================================================================
# ESTADO
# ==============================================================================
enum State { IDLE, CHASE, ATTACK, STUN, FREEZE, DEAD }
# setter: toda troca de estado (inclusive nas classes filhas) avisa se o inimigo entrou ou saiu
# do alerta. Alerta = qualquer estado além de IDLE e DEAD (perseguindo, atacando, stun, freeze)
var state: State = State.IDLE:
	set(value):
		var was_alert := _is_alert()
		state = value
		if _is_alert() != was_alert:
			_announce_alert(not was_alert)

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var detection_range: float = 1400.0
@export var lose_range_mult: float = 1.5 # só larga o alvo além de detection_range * isso (evita ficar alternando)
@export var drop_table: DropTable
## Imune à skill Restringir do lobo (boss)
@export var restrain_immune := false

@export_group("IA do lobo")
## Peso na escolha de alvo da IA do lobo (Morder). Acima de 1 = alvo prioritário (Sniper, Sacerdote);
## 0 = a IA não morde (Bomber, que explodiria do lado do lobo)
@export var ai_priority: float = 1.0
@export_group("")

# Alvo ponderado (Tank, Investida, Soldados A/B, Sniper): em vez do mais perto, escolhe pela
# distância e por quem está lutando com ele; e o aggro troca de alvo depois de x acertos de quem
# não era o alvo, se o alvo atual não está lutando com ele. Desligado = sempre o mais perto
@export_group("Alvo ponderado")
@export var weighted_targeting := false
## Quanto (px) um candidato "em luta" comigo conta como se estivesse mais perto
@export var engaged_bonus: float = 450.0
## Mais perto que isso (px) já conta como em luta
@export var engaged_distance: float = 260.0
## Bônus (px) do alvo atual: o outro precisa ser melhor por essa margem pra trocar
@export var switch_margin: float = 150.0
## Acertos de quem não é o alvo (dentro de aggro_window) que fazem o aggro virar pra ele
@export var aggro_hits: int = 3
## Janela (s) em que os acertos contam; também é quanto tempo um acerto deixa o atacante "em luta"
@export var aggro_window: float = 5.0
## Depois de virar o aggro, fica nesse alvo por esse tempo (s), a não ser pelo Atrair
@export var aggro_lock_time: float = 4.0
@export_group("")

# Avanço (lunge) do ataque. Todo inimigo tem, mas o padrão é 0 = sem avanço.
# Ranged (ou quem não quer lunge) simplesmente não mexe nesses valores.
@export_group("Avanço do ataque")
@export var lunge_distance: float = 0.0 # distância que avança a cada golpe (0 = desligado)
@export var lunge_delay: float = 0.12 # tempo entre começar o ataque e iniciar o avanço
@export var lunge_duration: float = 0.15 # duração do movimento de avanço

# Aviso antes do golpe (telegraph). Padrão de todo inimigo: a classe filha chama
# _start_telegraph() quando decide atacar e desfere o golpe em _on_telegraph_finished().
# Durante o aviso aparece um "!" sobre a cabeça e o Events avisa a zona de perigo (a IA do lobo esquiva)
@export_group("Aviso do ataque")
## Tempo (s) entre o aviso e o golpe. 0 = golpeia na hora, sem aviso
@export var telegraph_time: float = 0.0
## Mostra o "!" sobre a cabeça durante o aviso
@export var show_telegraph_marker: bool = true
## Cor do "!"
@export var telegraph_marker_color: Color = Color(1.0, 0.35, 0.25)
## Som do aviso do ataque (E13)
@export var telegraph_sfx: SoundFx
## Som de quando nota o jogador/lobo (entra em alerta)
@export var alert_sfx: SoundFx

# Convivência entre inimigos. Raios em unidades locais (multiplicados pela escala do nó)
@export_group("Desvio de outros inimigos")
@export var personal_radius: float = 7.0 # espaço que cada inimigo ocupa
@export var avoid_lookahead: float = 14.0 # o quanto à frente (além dos raios) enxerga outro inimigo
@export var separation_speed: float = 150.0 # velocidade máxima pra desfazer sobreposição

var _avoid_side: float = 0.0 # lado escolhido no desvio (0 = não está desviando)

# ==============================================================================
# NÓS E ESTADO INTERNO
# ==============================================================================
@onready var health_bar: EnemyHealthBar = get_node_or_null("EnemyHealthBar")

var _stun_timer: float = 0.0
var _freeze_timer: float = 0.0
var _frozen_visual := false
var _stun_visual := false
const FROZEN_TINT := Color(0.55, 0.8, 1.35) # azulado: "congelado no tempo"

# nomes com "lunge" de propósito: o Slime já tem o seu próprio _attack_direction
var _lunge_direction: Vector2 = Vector2.RIGHT
var _lunge_delay_timer: float = 0.0
var _lunge_remaining: float = 0.0

var taunt_target: Node2D = null # skill Atrair do lobo seta isso
var _taunt_timer: float = 0.0 # tempo restante do Atrair (tempo de jogo)
var _taunt_marker: Node2D # losango sobre a cabeça enquanto está atraído
var target: Node2D = null
var vision_ray: RayCast2D
var _hit_times := {} # grupo de quem me acertou -> Array[float] (tempo de jogo dos acertos)
var _aggro_target: Node2D = null
var _aggro_timer := 0.0
var _aggro_clock := 0.0 # tempo de jogo (pros acertos do aggro)

var is_telegraphing := false # entre o aviso e o golpe
var _telegraph_timer: float = 0.0
var _threat_active := false # zona de perigo anunciada no Events (até _end_threat)
var _telegraph_marker: Label # "!" sobre a cabeça
## Id pra continuar morto depois do respawn. Inimigo colocado na cena ganha um sozinho; quem
## nasce por código fica sem (as ondas são lembradas pela Room), a não ser que quem criou defina
var persist_id: StringName

# ==============================================================================
# CICLO DE VIDA E MÁQUINA DE ESTADOS
# ==============================================================================
func _ready() -> void:
	# sons padrão de inimigo (cada cena pode trocar no Inspector)
	if hurt_sfx == null:
		hurt_sfx = preload("res://resources/sfx/enemy_hurt.tres")
	if death_sfx == null:
		death_sfx = preload("res://resources/sfx/enemy_death.tres")
	# aviso de ataque sem som padrão (tocava demais); quem quiser põe telegraph_sfx na cena
	if alert_sfx == null:
		alert_sfx = preload("res://resources/sfx/enemy_alert.tres")
	super()
	
	if health_bar:
		health_bar.setup(health)
	
	add_to_group("enemy") # cria um group chamado enemies
	if hurtbox and not hurtbox.hit_by.is_connected(_on_hit_by):
		hurtbox.hit_by.connect(_on_hit_by)
	
	# raio de visão criado por código (evita configurar o nó em toda cena de inimigo)
	vision_ray = RayCast2D.new() # usado pra desviar de obstáculos
	vision_ray.collision_mask = 1 	 # só enxerga o mundo (a princípio)
	add_child(vision_ray)
	
	_setup_navigation() # Character: agente da malha + modo flutuante (top-down)

	if persist_id == &"" and owner != null:
		persist_id = Game.persistent_id(self)
	if persist_id != &"" and Game.is_consumed(persist_id):
		queue_free()
	
	
func _update_movement(delta: float) -> void:
	# se tá morto n se move
	if state == State.DEAD:
		move_velocity = Vector2.ZERO
		return
	# se tá vivo...
	if _frozen_visual and state != State.FREEZE:
		_set_frozen_visual(false) # saiu do freeze (acabou o tempo, stun por cima...)
	if _stun_visual and state != State.STUN:
		_set_stun_visual(false) # saiu do stun (acabou o tempo, freeze por cima...)
	_update_taunt(delta)
	_aggro_clock += delta
	_aggro_timer = maxf(_aggro_timer - delta, 0.0)
	target = _pick_target()
	
	# máquina de estados
	match state:
		State.IDLE:
			move_velocity = Vector2.ZERO
			# vê o alvo (distância + raio)? Começa a perseguir
			if target and _can_see(target):
				state = State.CHASE
		State.CHASE:
			if target == null or global_position.distance_to(target.global_position) > detection_range * lose_range_mult:
				state = State.IDLE
				move_velocity = Vector2.ZERO
				_has_path_target = false
				return
			_move_toward(_chase_destination())
		State.ATTACK:
			# parado, a não ser pelo avanço (lunge). Quem decide QUANDO entrar/sair
			# do ATTACK é a classe filha (_enter_attack_state / _exit_attack_state)
			_update_lunge(delta)
		State.STUN:
			move_velocity = Vector2.ZERO
			_stun_timer -= delta

			if _stun_timer <= 0.0:
				_has_path_target = false
				state = State.CHASE
		State.FREEZE:
			move_velocity = Vector2.ZERO
			knockback_velocity = Vector2.ZERO
			_freeze_timer -= delta

			if _freeze_timer <= 0.0:
				_has_path_target = false
				state = State.CHASE
	
func _is_alert() -> bool:
	return state != State.IDLE and state != State.DEAD

func _announce_alert(alerted: bool) -> void:
	if alerted:
		Events.enemy_alerted.emit(get_instance_id())
		if state != State.DEAD and is_inside_tree():
			Audio.play_2d(alert_sfx, global_position, Audio.BUS_CHARACTERS)
	else:
		Events.enemy_calmed.emit(get_instance_id())

# removido sem morrer (troca de chunk, sala descarregada): não pode deixar o combate "preso"
func _exit_tree() -> void:
	if _is_alert():
		_announce_alert(false)
	_end_threat() # nem uma zona de perigo "presa"

# ==============================================================================
# ATRAIR (skill do lobo, TDD 08/09): por um tempo, o alvo é quem atraiu
# ==============================================================================
func taunt(source: Node2D, duration: float) -> void:
	if state == State.DEAD or not is_instance_valid(source):
		return
	taunt_target = source
	_taunt_timer = maxf(_taunt_timer, duration)
	if state == State.IDLE:
		state = State.CHASE # quem foi atraído já viu o lobo: entra em alerta
	_show_taunt_marker(true)

func is_taunted() -> bool:
	return is_instance_valid(taunt_target)

func _update_taunt(delta: float) -> void:
	if taunt_target == null:
		return
	_taunt_timer -= delta
	var source_dead := not is_instance_valid(taunt_target) \
		or (taunt_target is Character and (taunt_target as Character).health.health <= 0)
	if _taunt_timer <= 0.0 or source_dead:
		taunt_target = null
		_taunt_timer = 0.0
		_has_path_target = false # volta a escolher o alvo normal
		_show_taunt_marker(false)

func _show_taunt_marker(value: bool) -> void:
	if value and _taunt_marker == null:
		_taunt_marker = Polygon2D.new()
		_taunt_marker.polygon = PackedVector2Array([Vector2(0, -9), Vector2(6, 0), Vector2(0, 9), Vector2(-6, 0)])
		_taunt_marker.color = Color(0.5, 0.93, 1.0) # cor do Vínculo: atraído pelo lobo
		_taunt_marker.z_index = 10
		add_child(_taunt_marker)
		# tamanho fixo na tela, acima da barra de vida (cada inimigo tem uma escala)
		_taunt_marker.scale = Vector2.ONE / global_scale.abs()
		var bar_offset := health_bar.position if health_bar else Vector2.ZERO
		_taunt_marker.position = bar_offset + Vector2(-bar_offset.x, -14.0 / global_scale.y)
	if _taunt_marker:
		_taunt_marker.visible = value

# ==============================================================================
# PERCEPÇÃO E PERSEGUIÇÃO
# ==============================================================================
func _pick_target() -> Node2D:
	# se ta com taunt, retorna ele de alvo
	if is_instance_valid(taunt_target):
		return taunt_target
	
	if weighted_targeting:
		return _pick_weighted_target()

	var best_target: Node2D = null
	var best_dist: float = INF
		
	var targets := get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("companion")
	
	# calcula pro player/companion a distância
	# comportamento padrão, se n ta com taunt, foca oq ta mais perto
	for t in targets:
		# calcula a distância (pitágoras) sem fazer o quadrado pra poupar processamento
		var dist := global_position.distance_squared_to(t.global_position)
		if dist < best_dist:
			best_dist = dist
			best_target = t
			
	return best_target

# ==============================================================================
# ALVO PONDERADO E AGGRO
# ==============================================================================
# nota = distância - bônus de quem está lutando comigo - margem do alvo atual (menor = melhor)
func _pick_weighted_target() -> Node2D:
	if is_instance_valid(_aggro_target) and _aggro_timer > 0.0 and _is_valid_target(_aggro_target):
		return _aggro_target
	var best: Node2D = null
	var best_score := INF
	for t in _target_candidates():
		var score := global_position.distance_to(t.global_position)
		if _is_engaged_with(t):
			score -= engaged_bonus
		if t == target:
			score -= switch_margin
		if score < best_score:
			best_score = score
			best = t
	return best

func _target_candidates() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for t in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("companion"):
		if _is_valid_target(t):
			result.append(t)
	return result

func _is_valid_target(t: Node) -> bool:
	var c := t as Character
	return c != null and c.health and c.health.health > 0 and c.is_inside_tree()

## O candidato está lutando comigo? Lobo: mordendo/focando em mim. Player: me acertou há pouco.
## Os dois: perto (engaged_distance)
func _is_engaged_with(t: Node2D) -> bool:
	if global_position.distance_to(t.global_position) <= engaged_distance:
		return true
	if t.is_in_group("companion") and t.has_method("is_fighting") and t.is_fighting(self):
		return true
	var group := &"player" if t.is_in_group("player") else &"companion"
	var times: Array = _hit_times.get(group, [])
	return not times.is_empty() and _aggro_clock - float(times.back()) <= aggro_window

func _on_hit_by(source: StringName) -> void:
	var times: Array = _hit_times.get(source, [])
	times.append(_aggro_clock)
	while not times.is_empty() and _aggro_clock - float(times[0]) > aggro_window:
		times.pop_front()
	_hit_times[source] = times
	if not weighted_targeting or is_instance_valid(taunt_target):
		return
	# acertado por quem não é o alvo, x vezes, e o alvo não está lutando comigo: o aggro vira
	if not is_instance_valid(target) or target.is_in_group(source):
		return
	if times.size() < aggro_hits or _is_engaged_with(target):
		return
	var attacker := get_tree().get_first_node_in_group(source) as Node2D
	if attacker and _is_valid_target(attacker):
		_aggro_target = attacker
		_aggro_timer = aggro_lock_time
		target = attacker

# percepção: dentro do alcance E sem parede no meio
func _can_see(t: Node2D) -> bool:
	var to := t.global_position - global_position
	if to.length() > detection_range:
		return false

	return _has_clear_line_of_sight(t)

func _has_clear_line_of_sight(t: Node2D) -> bool:
	vision_ray.target_position = vision_ray.to_local(t.global_position)
	vision_ray.force_raycast_update() # atualiza o raio agora, não no próximo frame de física
	return not vision_ray.is_colliding() # se colide c/ parede no caminho, retorna false
	
# método virtual: pra onde ir enquanto persegue. Quem flanqueia sobrescreve
func _chase_destination() -> Vector2:
	return target.global_position

# vai até pos seguindo a rota da malha. Cada tipo de inimigo só escolhe o destino
func _move_toward(pos: Vector2) -> void:
	move_velocity = _avoid_enemies(_nav_velocity(pos, get_speed()))

func _world_radius() -> float:
	return personal_radius * absf(global_scale.x)

# ==============================================================================
# DESVIO DE OUTROS INIMIGOS
# ==============================================================================
# Se há um inimigo na frente, gira a direção pra contorná-lo. Mantém o lado até o caminho
# ficar livre (senão ele fica tremendo entre esquerda e direita)
func _avoid_enemies(desired: Vector2) -> Vector2:
	if desired == Vector2.ZERO:
		return desired

	var forward := desired.normalized()
	var blocker: Enemy = null
	var best_dist := INF

	for node in get_tree().get_nodes_in_group("enemy"):
		var other := node as Enemy
		if other == null or other == self:
			continue
		var to := other.global_position - global_position
		var dist := to.length()
		var reach := _world_radius() + other._world_radius() + avoid_lookahead * absf(global_scale.x)
		var side_gap := absf(forward.cross(to))
		if dist < reach and dist < best_dist and forward.dot(to) > 0.0 and side_gap < _world_radius() + other._world_radius():
			blocker = other
			best_dist = dist

	if blocker == null:
		_avoid_side = 0.0
		return desired

	if _avoid_side == 0.0:
		# contorna pelo lado oposto ao do bloqueador
		_avoid_side = -1.0 if forward.cross(blocker.global_position - global_position) > 0.0 else 1.0

	for angle: float in [PI / 3.0, PI / 2.0]:
		for side: float in [_avoid_side, -_avoid_side]:
			var dir := forward.rotated(angle * side)
			# não desvia pra dentro de parede ou de outro corpo
			if not test_move(global_transform, dir * _world_radius()):
				_avoid_side = side
				return dir * desired.length()

	return Vector2.ZERO # sem saída: espera o caminho abrir

# Afasta inimigos sobrepostos (vale também parado/atacando, que não passa pelo desvio)
func _separate(delta: float) -> void:
	var push := Vector2.ZERO
	for node in get_tree().get_nodes_in_group("enemy"):
		var other := node as Enemy
		if other == null or other == self:
			continue
		var away := global_position - other.global_position
		var min_dist := _world_radius() + other._world_radius()
		var dist := away.length()
		if dist >= min_dist:
			continue
		# exatamente no mesmo ponto: o id decide o lado, pra irem em direções opostas
		var dir := away / dist if dist > 0.01 else (Vector2.RIGHT if get_instance_id() > other.get_instance_id() else Vector2.LEFT)
		push += dir * (1.0 - dist / min_dist)

	if push != Vector2.ZERO:
		move_and_collide(push.limit_length(1.0) * separation_speed * delta) # respeita paredes

func _physics_process(delta: float) -> void:
	super(delta)
	if state != State.DEAD and state != State.FREEZE:
		_separate(delta)

# ==============================================================================
# ATAQUE
# ==============================================================================
### Ataque / Lunge
# Helpers pra inimigos que atacam com arma (a arma avisa início e fim por signal).
# O Slime não usa isso (ataca por colisão, tem o lunge dele baseado em velocidade).

# Entra no estado ATTACK e trava a direção do avanço no início do golpe.
# Se o alvo se mover, o inimigo não muda o rumo no meio do golpe.
func _enter_attack_state() -> void:
	if state != State.CHASE:
		return

	state = State.ATTACK
	move_velocity = Vector2.ZERO

	if is_instance_valid(target):
		_lunge_direction = global_position.direction_to(target.global_position)

	_lunge_delay_timer = lunge_delay
	_lunge_remaining = lunge_distance

# Volta a perseguir quando o golpe termina.
func _exit_attack_state() -> void:
	_reset_lunge()

	if state == State.ATTACK:
		state = State.CHASE

		# Força atualização da navegação ao voltar a perseguir.
		_has_path_target = false
		_path_timer = 0.0

# Converte a distância desejada em velocidade. O movimento real continua
# sendo aplicado pelo Character.move_and_slide().
func _update_lunge(delta: float) -> void:
	move_velocity = Vector2.ZERO

	# sem lunge configurado (ex: ranged): não faz nada
	if lunge_distance <= 0.0 or lunge_duration <= 0.0 or delta <= 0.0:
		return

	# Aguarda um pouco antes do avanço, deixando o início do golpe visível
	if _lunge_delay_timer > 0.0:
		_lunge_delay_timer = maxf(_lunge_delay_timer - delta, 0.0)
		return

	if _lunge_remaining <= 0.0:
		return

	var lunge_speed := lunge_distance / lunge_duration
	var step := minf(lunge_speed * delta, _lunge_remaining)
	_lunge_remaining -= step

	move_velocity = _lunge_direction * (step / delta)

func _reset_lunge() -> void:
	_lunge_delay_timer = 0.0
	_lunge_remaining = 0.0
	move_velocity = Vector2.ZERO

# método virtual: interrompe qualquer ataque em andamento (stun, freeze, morte...).
# Quem tem arma/hitbox sobrescreve, chama super() e cancela o que for dele.
func _cancel_attack() -> void:
	_reset_lunge()
	_cancel_telegraph()

# ==============================================================================
# AVISO DO ATAQUE (telegraph)
# ==============================================================================
# Fluxo na classe filha:
#   1. decidiu atacar: _start_telegraph(from, to, raio). Fica parada/mirando (decisão dela)
#   2. todo frame, no _update_movement dela: _tick_telegraph(delta) (ela escolhe o ponto do
#      frame em que o tempo avança, pra manter a ordem do ataque dela)
#   3. o tempo acabou: a base chama _on_telegraph_finished(), onde ela desfere o golpe
#   4. o golpe acabou: _end_threat() (stun, freeze e morte já chamam via _cancel_attack)
# A zona de perigo é uma "cápsula": o segmento from → to com raio radius (from == to: círculo)

## Começa o aviso. duration < 0 = usa telegraph_time. Com tempo 0 golpeia na hora.
## hit_delay: quanto o dano demora depois do golpe sair (ex: frame de impacto da animação);
## só entra no tempo avisado pelo Events, o "!" dura duration
## Em cima de uma plataforma móvel (esgoto): quem anda pela malha sairia dela e cairia
func is_riding_platform() -> bool:
	for node in get_tree().get_nodes_in_group(&"sewer_platforms"):
		if node.has_method("carries") and node.carries(self):
			return true
	return false

func _start_telegraph(from: Vector2, to: Vector2, radius: float, duration := -1.0, hit_delay := 0.0) -> void:
	var time := telegraph_time if duration < 0.0 else duration
	_threat_active = true
	Events.enemy_attack_telegraphed.emit(get_instance_id(), from, to, radius, time + hit_delay)
	_begin_telegraph(time)

## Igual ao _start_telegraph, com a zona num caminho de vários trechos (tiro com ricochete)
func _start_telegraph_path(points: PackedVector2Array, radius: float, duration := -1.0, hit_delay := 0.0) -> void:
	var time := telegraph_time if duration < 0.0 else duration
	_threat_active = true
	Events.enemy_attack_telegraphed_path.emit(get_instance_id(), points, radius, time + hit_delay)
	_begin_telegraph(time)

func _begin_telegraph(time: float) -> void:
	if time <= 0.0:
		_on_telegraph_finished()
		return
	is_telegraphing = true
	_telegraph_timer = time
	Audio.play_2d(telegraph_sfx, global_position, Audio.BUS_CHARACTERS)
	_show_telegraph_marker(true)

## Avança o aviso; quando acaba, chama _on_telegraph_finished()
func _tick_telegraph(delta: float) -> void:
	if not is_telegraphing:
		return
	_telegraph_timer -= delta
	if _telegraph_timer <= 0.0:
		is_telegraphing = false
		_telegraph_timer = 0.0
		_show_telegraph_marker(false)
		_on_telegraph_finished()

## Cancela o aviso e a zona de perigo (sem golpear)
func _cancel_telegraph() -> void:
	if is_telegraphing:
		is_telegraphing = false
		_telegraph_timer = 0.0
		_show_telegraph_marker(false)
	_end_threat()

## O golpe avisado acabou: a zona de perigo some
func _end_threat() -> void:
	if not _threat_active:
		return
	_threat_active = false
	Events.enemy_attack_ended.emit(get_instance_id())

# método virtual: o aviso acabou, a classe filha desfere o golpe
func _on_telegraph_finished() -> void:
	pass

# "!" sobre a cabeça, no mesmo esquema do losango do Atrair (tamanho fixo na tela)
func _show_telegraph_marker(value: bool) -> void:
	if not show_telegraph_marker:
		return
	if value and _telegraph_marker == null:
		_telegraph_marker = Label.new()
		Lighting.unshaded(_telegraph_marker) # aviso: visível no escuro
		_telegraph_marker.text = "!"
		_telegraph_marker.add_theme_font_size_override("font_size", 30)
		_telegraph_marker.add_theme_color_override("font_color", telegraph_marker_color)
		_telegraph_marker.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02))
		_telegraph_marker.add_theme_constant_override("outline_size", 8)
		_telegraph_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_telegraph_marker.z_index = 10
		add_child(_telegraph_marker)
		_telegraph_marker.size = Vector2(30, 40)
		_telegraph_marker.pivot_offset = Vector2(15, 40)
		_telegraph_marker.scale = Vector2.ONE / global_scale.abs()
		var bar_offset := health_bar.position if health_bar else Vector2.ZERO
		# o pivot (base do "!") fica centrado no x = 0, acima da barra de vida e do losango
		# do Atrair (que vai até ~23 px de tela acima da barra)
		_telegraph_marker.position = Vector2(-15.0, bar_offset.y - 26.0 / absf(global_scale.y) - 40.0)
	if _telegraph_marker:
		_telegraph_marker.visible = value

# ==============================================================================
# STUN E CONGELAMENTO (Restringir)
# ==============================================================================
func stun(duration: float) -> void:
	if state == State.DEAD:
		return

	_cancel_attack() # tem que vir ANTES de mudar o state (o cancel pode emitir attack_finished)
	_stun_timer = maxf(_stun_timer, duration)
	state = State.STUN
	move_velocity = Vector2.ZERO
	_set_stun_visual(true)

# amarelo enquanto atordoado: mesmo efeito do Character (CharacterFX), com o estado do Enemy
func _set_stun_visual(value: bool) -> void:
	if value == _stun_visual:
		return
	_stun_visual = value
	if value:
		_start_stun_visual()
	else:
		_end_stun_visual()

func freeze(duration: float) -> void:
	if state == State.DEAD:
		return

	_cancel_attack()
	_freeze_timer = maxf(_freeze_timer, duration)
	state = State.FREEZE
	move_velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	_set_frozen_visual(true)

# congelado no tempo: azulado e com a animação parada
func _set_frozen_visual(value: bool) -> void:
	_frozen_visual = value
	fx.set_tint_color(FROZEN_TINT)
	fx.set_effect(CharacterFX.TINT, 1.0 if value else 0.0)
	var animated := damage_flash_target as AnimatedSprite2D
	if animated:
		# speed_scale (e não pause): os inimigos chamam play() todo frame
		animated.speed_scale = 0.0 if value else 1.0

# ==============================================================================
# MORTE E DROPS
# ==============================================================================
func _drop_loot() -> void:
	if drop_table == null:
		return
	
	var scene := drop_table.roll(drop_table.need_in(get_tree())) # pouca vida: mais cura e buff
	if scene == null: # se n retornou nenhum item, n droppa nada
		return

	# direto na chunk (a Room só conta Enemy), no chão onde estavam os pés
	var holder := _pickup_holder()
	var feet := get_node_or_null("FeetShape") as Node2D
	var drop_position := feet.global_position if feet else global_position
	var pickup := scene.instantiate() as Node2D
	# transform local que dá escala 1 no mundo (a chunk tem escala 5)
	pickup.transform = holder.global_transform.affine_inverse() * Transform2D(0.0, drop_position)
	holder.add_child.call_deferred(pickup) # a morte acontece em callback de física

func _pickup_holder() -> Node2D:
	var node := get_parent()
	while node != null and not node is Chunk:
		node = node.get_parent()
	return node as Node2D if node != null else get_parent() as Node2D

func _mark_defeated() -> void:
	if persist_id != &"":
		Events.object_consumed.emit(persist_id)

func _on_died() -> void:
	_cancel_attack() # antes do DEAD, pelo mesmo motivo do stun
	state = State.DEAD
	_mark_defeated()
	_drop_loot()
	queue_free() # placeholder por enquanto, n droppa item e etc. Dps adiciona aq
