extends Enemy
class_name Boss

# Rei Corrompido (GDD 05, TDD 09): boss final, no fim do Chunk2.
# - Herda de Enemy, imune a empurrão (knockback_resistance = 1), ao Restringir e ao stun de fora
#   (mordida do lobo). Só fica atordoado pela própria Investida (stagger).
# - Fases pela vida (phase_thresholds): a troca cancela o ataque, deixa o boss invulnerável por
#   um instante, muda o tom do sprite e solta uma fala.
# - Ciclo: reposiciona (CHASE) por rest_time -> sorteia um BossAttack (filhos de Attacks) por peso
#   -> ATTACK até o ataque terminar -> volta.
# - Nasce pela Room da arena (RoomSpawn): ela tranca a porta e lembra a vitória.
#   A HUD e o World só ouvem o Events (boss_started, boss_health_changed, boss_defeated...).

@export var boss_name := "Rei Corrompido"

@export_group("Fases")
## Fração da vida máxima em que começa cada fase seguinte (fase 2, fase 3)
@export var phase_thresholds: Array[float] = [0.66, 0.33]
## Tempo (s) da transformação entre fases: parado e invulnerável
@export var phase_transition_time := 1.6
## Tom do sprite em cada fase (multiplica a cor; Color.WHITE = original)
@export var phase_tints: Array[Color] = [Color.WHITE, Color(0.92, 0.8, 1.1), Color(1.1, 0.68, 0.75)]
## Escala do sprite em cada fase (a transformação o deixa maior)
@export var phase_scales: Array[float] = [1.0, 1.08, 1.16]
## Fala ao começar a luta e ao entrar em cada fase (índice 0 = início, 1 = fase 2, 2 = fase 3)
@export var phase_lines: Array[String] = [
	"Quem... ousa entrar... na minha torre?",
	"Eu... te mandei... buscar o artefato...",
	"A coroa... é MINHA! O tempo... é MEU!",
]

@export_group("Ritmo")
## Tempo (s) se reposicionando entre ataques, por fase
@export var rest_time_by_phase: Array[float] = [1.6, 1.2, 0.9]
## Distância (px do mundo) que tenta manter do jogador entre ataques
@export var preferred_distance := 650.0
## Fora desta faixa de distância do jogador, a posição é ruim e ele se reposiciona
@export var min_distance := 320.0
@export var max_distance := 1150.0

@export_group("Reposicionamento (avanço rápido)")
## Velocidade do avanço que reposiciona (não causa dano)
@export var dash_speed := 1300.0
## Chance de se reposicionar no começo de cada descanso, mesmo numa posição boa
@export_range(0.0, 1.0) var dash_chance := 0.5
## Ângulo (graus) que gira em volta do jogador: flanqueia em vez de ir direto
@export var flank_angle_min := 50.0
@export var flank_angle_max := 120.0
## Distância mínima das paredes e pilares pra posição contar como boa (px do mundo)
@export var wall_clearance := 170.0

@export_group("Cristais de Ancoragem")
## Fase em que os cristais aparecem (nos Marker2D do grupo "boss_crystal_point")
@export var crystal_phase := 3
@export var crystal_health := 120
## Dano recebido enquanto houver cristal de pé (defesa alta)
@export_range(0.0, 1.0) var crystal_damage_mult := 0.2
## Janela de dano cheio depois de cada cristal destruído (s)
@export var crystal_window := 4.0
@export var crystal_shield_color := Color(0.6, 0.85, 1.0)

@export_group("Invocações")
## Inimigos chamados um a um ao entrar na fase 2 (ordem da lista). Vazio: nenhum
@export var phase2_summons: Array[PackedScene] = []
## Inimigos chamados um a um ao entrar na fase 3
@export var phase3_summons: Array[PackedScene] = []
## Intervalo entre uma invocação e a próxima (s)
@export var summon_interval := 3.5
## Tempo do portal aberto antes do inimigo sair dele (s)
@export var summon_portal_time := 0.9
## Máximo de invocados vivos ao mesmo tempo (espera alguém morrer pra chamar o próximo)
@export var max_summoned_alive := 5
## Distância do chefe onde o portal abre (px), sempre longe do jogador
@export var summon_distance_min := 300.0
@export var summon_distance_max := 650.0
## Efeito do portal (cena com Sprite2D). Vazio: só a explosão de partículas
@export var summon_portal_scene: PackedScene = preload("res://scenes/props/ambient/VoidRift.tscn")
@export_group("Dano recebido")
## Multiplicador do dano enquanto atordoado pela Investida (a principal janela de dano)
@export var stagger_damage_mult := 1.5
## Pulso temporal: dano máximo, como fração da vida máxima (GDD: ~5%)
@export var pulse_damage_cap_ratio := 0.05
@export_group("")

var phase := 1
## Outros efeitos (Cristais de Ancoragem) mexem nisso. 1 = dano normal
var damage_taken_mult := 1.0
## Velocidade que o ataque em andamento quer (Investida). O boss aplica no estado ATTACK
var attack_velocity := Vector2.ZERO

var _engaged := false
var _transitioning := false
var _rest_timer := 0.0
var _current_attack: BossAttack
var _last_attack: BossAttack
var _attack_serial := 0
var _phase_timer: Timer
var _sprite_tween: Tween
var _crystals: Array[BossCrystal] = []
var _window_timer := 0.0
var _crystal_bubble: ShieldBubble
var _rest_fresh := false # o descanso acabou de começar (decide se reposiciona)
var _dash_target := Vector2.INF
var _dash_time := 0.0
var _dash_fx_timer := 0.0
var _dash_tries := 0
var _summoned: Array[Enemy] = [] # invocados vivos (morrem junto com o chefe)
var _summon_serial := 0 # troca de fase cancela a fila da fase anterior

@onready var sprite: DirectionalSprite = $AnimatedSprite2D
@onready var attacks_root: Node = $Attacks

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super()
	# a barra do boss é a da HUD: a de cima da cabeça só fica pra posicionar os marcadores
	if health_bar:
		health_bar.self_modulate.a = 0.0
	_phase_timer = Timer.new()
	_phase_timer.one_shot = true
	_phase_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_phase_timer.timeout.connect(_end_phase_transition)
	add_child(_phase_timer)
	_engage.call_deferred() # nasce quando o jogador entra na arena: a luta já começa

func _engage() -> void:
	if _engaged or state == State.DEAD:
		return
	_engaged = true
	state = State.CHASE
	_begin_rest(_rest_time())
	Events.boss_started.emit(boss_name, health.max_health)
	Events.boss_health_changed.emit(health.health, health.max_health)
	_say(0)

# ==============================================================================
# MOVIMENTO E MÁQUINA DE ESTADOS (substitui a do Enemy)
# ==============================================================================
func _update_movement(delta: float) -> void:
	if state == State.DEAD:
		move_velocity = Vector2.ZERO
		return
	if _stun_visual and state != State.STUN:
		_set_stun_visual(false)
	_update_taunt(delta)
	_update_crystal_defense(delta)
	target = _pick_target()

	match state:
		State.IDLE:
			move_velocity = Vector2.ZERO
		State.CHASE:
			if _transitioning or target == null:
				move_velocity = Vector2.ZERO
			elif _dash_target.is_finite():
				_update_dash(delta)
			else:
				_update_rest(delta)
		State.ATTACK:
			move_velocity = attack_velocity
		State.STUN:
			move_velocity = Vector2.ZERO
			_stun_timer -= delta
			if _stun_timer <= 0.0:
				_has_path_target = false
				state = State.CHASE
				_begin_rest(_rest_time() * 0.5)
		_:
			move_velocity = Vector2.ZERO
	_update_animation()

# ==============================================================================
# DESCANSO E REPOSICIONAMENTO
# ==============================================================================
# Entre ataques fica parado, virado pro jogador. No começo do descanso avança rápido pra um
# flanco se a posição está ruim (perto/longe demais, sem linha de visão, colado na parede) ou,
# às vezes, só pra mudar o ângulo. Antes de atacar confere de novo
func _begin_rest(time: float) -> void:
	_rest_timer = time
	_rest_fresh = true
	_dash_tries = 0

func _update_rest(delta: float) -> void:
	move_velocity = Vector2.ZERO
	if _rest_fresh:
		_rest_fresh = false
		if _bad_position() or randf() < dash_chance:
			_start_dash()
			return
	_rest_timer -= delta
	if _rest_timer > 0.0:
		return
	if _dash_tries < 2 and _bad_position() and _start_dash():
		_rest_timer = 0.2
		return
	_start_attack()

func _bad_position() -> bool:
	var player := _player()
	if player == null:
		return false
	var distance := global_position.distance_to(player.global_position)
	return distance < min_distance or distance > max_distance \
		or not _clear_line(muzzle_position(), player.global_position) \
		or _near_wall(global_position)

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D

func _clear_line(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

func _near_wall(point: Vector2) -> bool:
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if not _clear_line(point, point + dir * wall_clearance):
			return true
	return false

## Escolhe um ponto de flanco em volta do jogador e avança até ele. false = nenhum ponto bom
func _start_dash() -> bool:
	_dash_tries += 1
	var player := _player()
	if player == null:
		return false
	var map := get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return false
	var away := (global_position - player.global_position).angle()
	for i in 16:
		var side := 1.0 if randf() < 0.5 else -1.0
		var angle := away + side * deg_to_rad(randf_range(flank_angle_min, flank_angle_max))
		var point := player.global_position + Vector2.RIGHT.rotated(angle) * preferred_distance * randf_range(0.85, 1.15)
		var snapped := NavigationServer2D.map_get_closest_point(map, point)
		if snapped.distance_to(point) > 40.0 or snapped.distance_to(global_position) < 250.0:
			continue
		if _near_wall(snapped) or not _clear_line(snapped + Vector2(0, -30) * global_scale, player.global_position):
			continue
		_dash_target = snapped
		_dash_time = 0.0
		_has_path_target = false
		fx.flash(Color(1.6, 1.3, 2.2), 0.25)
		return true
	return false

func _update_dash(delta: float) -> void:
	_dash_time += delta
	move_velocity = _nav_velocity(_dash_target, dash_speed)
	_dash_fx_timer -= delta
	if _dash_fx_timer <= 0.0:
		_dash_fx_timer = 0.05
		SkillFX.burst(fx_parent(), global_position + Vector2(0, -20) * global_scale, Color(0.6, 0.4, 1.0, 0.8), 6, 90.0)
	var arrived := global_position.distance_to(_dash_target) < 50.0
	var stuck := _dash_time > 0.25 and move_velocity == Vector2.ZERO
	if arrived or stuck or _dash_time > 1.5:
		_dash_target = Vector2.INF
		move_velocity = Vector2.ZERO
		_has_path_target = false

func _update_animation() -> void:
	var moving := move_velocity.length() > 5.0
	var look := move_velocity if moving else Vector2.ZERO
	if not moving and is_instance_valid(target):
		look = target.global_position - global_position
	sprite.update_facing_lateral(look)
	sprite.play_move(moving)

func _rest_time() -> float:
	return rest_time_by_phase[clampi(phase - 1, 0, rest_time_by_phase.size() - 1)] if not rest_time_by_phase.is_empty() else 1.0

# ==============================================================================
# ATAQUES
# ==============================================================================
func _start_attack() -> void:
	var attack := _pick_attack()
	if attack == null:
		_begin_rest(_rest_time()) # nenhum liberado agora: descansa mais um pouco
		return
	_run_attack(attack)

## Teste e depuração: força um ataque pelo nome do nó (ignora fase e cooldown)
func force_attack(attack_name: StringName) -> void:
	var attack := attacks_root.get_node_or_null(NodePath(attack_name)) as BossAttack
	if attack == null or state == State.DEAD or _transitioning:
		return
	_cancel_attack()
	if state == State.STUN or state == State.IDLE:
		state = State.CHASE
	_run_attack(attack)

func _run_attack(attack: BossAttack) -> void:
	_attack_serial += 1
	var serial := _attack_serial
	_current_attack = attack
	_last_attack = attack
	state = State.ATTACK
	attack_velocity = Vector2.ZERO
	move_velocity = Vector2.ZERO
	await attack.run(self)
	if serial != _attack_serial:
		return # cancelado: quem cancelou já cuidou do estado
	_current_attack = null
	attack_velocity = Vector2.ZERO
	end_telegraph()
	release_pose()
	if state == State.ATTACK:
		state = State.CHASE
		_has_path_target = false
		_begin_rest(_rest_time())

# sorteio por peso entre os liberados; evita repetir o último se houver outro
func _pick_attack() -> BossAttack:
	var options: Array[BossAttack] = []
	for child in attacks_root.get_children():
		var attack := child as BossAttack
		if attack and attack.is_available(phase):
			options.append(attack)
	if options.size() > 1 and _last_attack in options:
		options.erase(_last_attack)
	var total := 0.0
	for attack in options:
		total += attack.weight
	if total <= 0.0:
		return null
	var roll := randf() * total
	for attack in options:
		roll -= attack.weight
		if roll <= 0.0:
			return attack
	return options.back()

func _cancel_attack() -> void:
	super()
	_attack_serial += 1
	attack_velocity = Vector2.ZERO
	if _current_attack:
		_current_attack.cancel()
		_current_attack = null
	end_telegraph()
	release_pose()
	if state == State.ATTACK:
		state = State.CHASE
		_has_path_target = false
		_begin_rest(_rest_time())

# ==============================================================================
# APOIO AOS ATAQUES (BossAttack)
# ==============================================================================
## Aviso do ataque: "!" sobre a cabeça e a zona de perigo pro lobo esquivar (cápsula from -> to)
func telegraph(from: Vector2, to: Vector2, radius: float, delay: float, marker := true) -> void:
	_threat_active = true
	Events.enemy_attack_telegraphed.emit(get_instance_id(), from, to, radius, delay)
	if marker:
		_show_telegraph_marker(true)

## O golpe avisado saiu ou foi cancelado
func end_telegraph() -> void:
	_show_telegraph_marker(false)
	_end_threat()

## De onde saem os projéteis: o peito do Rei (a origem do nó fica nos pés)
func muzzle_position() -> Vector2:
	return global_position + Vector2(0, -30) * global_scale

## Para onde mirar: o alvo atual (o jogador, ou o lobo durante o Atrair)
func aim_target() -> Node2D:
	if is_instance_valid(target):
		return target
	return get_tree().get_first_node_in_group("player") as Node2D

## O boss foca o jogador (não o mais próximo, como os inimigos comuns): senão o lobo, sempre
## colado mordendo, puxaria todos os ataques. O Atrair continua valendo
func _pick_target() -> Node2D:
	if is_instance_valid(taunt_target):
		return taunt_target
	var player := get_tree().get_first_node_in_group("player") as Node2D
	return player if player else super()

## Alvo da Investida: o jogador, ou o lobo quando ele foi deixado de isca (Ficar parado ou
## Mover pelo menu) e está mais perto. O Atrair também vale
func charge_target() -> Node2D:
	if is_instance_valid(taunt_target):
		return taunt_target
	var player := _player()
	var wolf := get_tree().get_first_node_in_group("companion") as Companion
	if wolf and (wolf.state == Companion.State.HOLD or wolf.state == Companion.State.COMMANDED) \
			and (player == null or global_position.distance_to(wolf.global_position) < global_position.distance_to(player.global_position)):
		return wolf
	return player

## Pose de preparação (o Rei se ergue): sem animação de ataque na arte, o sprite sobe um pouco
func windup_pose(time: float) -> void:
	var tween := create_tween()
	tween.tween_property(sprite, "offset:y", -37.0, time * 0.6).set_trans(Tween.TRANS_SINE)

func release_pose() -> void:
	if not is_instance_valid(sprite) or is_equal_approx(sprite.offset.y, -32.0):
		return
	var tween := create_tween()
	tween.tween_property(sprite, "offset:y", -32.0, 0.12)

# ==============================================================================
# FASES
# ==============================================================================
func _on_health_changed(current: int, maximum: int) -> void:
	super(current, maximum)
	Events.boss_health_changed.emit(current, maximum)
	if current <= 0 or state == State.DEAD:
		return
	var next := phase
	while next <= phase_thresholds.size() and current <= maximum * phase_thresholds[next - 1]:
		next += 1
	if next > phase:
		_enter_phase(next)

func _enter_phase(new_phase: int) -> void:
	phase = new_phase
	_summon_serial += 1 # para a fila de invocações da fase anterior
	_cancel_attack()
	_dash_target = Vector2.INF
	if state == State.STUN:
		state = State.CHASE
	_transitioning = true
	hurtbox.set_detectable(false)
	move_velocity = Vector2.ZERO

	var index := clampi(phase - 1, 0, 2)
	var final_scale := Vector2.ONE * (phase_scales[index] if index < phase_scales.size() else 1.0)
	if _sprite_tween:
		_sprite_tween.kill()
	_sprite_tween = create_tween()
	_sprite_tween.tween_property(sprite, "scale", final_scale * 1.15, phase_transition_time * 0.4) \
		.set_trans(Tween.TRANS_SINE)
	_sprite_tween.tween_property(sprite, "scale", final_scale, phase_transition_time * 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fx.flash(Color(2.0, 1.6, 2.4), phase_transition_time * 0.6)
	if index < phase_tints.size():
		fx.set_tint_color(phase_tints[index])
		fx.set_effect(CharacterFX.TINT, 1.0, phase_transition_time * 0.5)
	SkillFX.burst(fx_parent(), global_position, Color(0.75, 0.55, 1.0), 30, 320.0)

	_phase_timer.start(phase_transition_time)
	Events.boss_phase_changed.emit(phase)
	_say(phase - 1)

func _end_phase_transition() -> void:
	_transitioning = false
	if state == State.DEAD:
		return
	hurtbox.set_detectable(true)
	_begin_rest(0.5)
	if phase == crystal_phase:
		_spawn_crystals()
	if phase == 2:
		_start_summons(phase2_summons)
	elif phase == 3:
		_start_summons(phase3_summons)

# ==============================================================================
# INVOCAÇÕES (fases 2 e 3)
# ==============================================================================
# um por vez, no intervalo: abre o portal num ponto do chão longe do jogador e o inimigo sai.
# Entram no mesmo container do chefe (o da Room), então a sala só termina quando todos morrem
func _start_summons(list: Array[PackedScene]) -> void:
	_summon_serial += 1
	var serial := _summon_serial
	for scene in list:
		if scene == null:
			continue
		while _alive_summons() >= max_summoned_alive:
			await get_tree().create_timer(0.5, false).timeout
			if serial != _summon_serial or state == State.DEAD or not is_inside_tree():
				return
		var point := _summon_point()
		_open_portal(point)
		await get_tree().create_timer(summon_portal_time, false).timeout
		if serial != _summon_serial or state == State.DEAD or not is_inside_tree():
			return
		_summon(scene, point)
		await get_tree().create_timer(summon_interval, false).timeout
		if serial != _summon_serial or state == State.DEAD or not is_inside_tree():
			return

func _alive_summons() -> int:
	_summoned = _summoned.filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion() and e.state != State.DEAD)
	return _summoned.size()

# ponto na malha de navegação, a uma distância do chefe e afastado do jogador
func _summon_point() -> Vector2:
	var map := get_world_2d().navigation_map
	var player := _player()
	var best := global_position
	for i in 12:
		var dir := Vector2.RIGHT.rotated(randf() * TAU)
		var p := NavigationServer2D.map_get_closest_point(map, global_position + dir * randf_range(summon_distance_min, summon_distance_max))
		if player == null or p.distance_to(player.global_position) > 350.0:
			return p
		best = p
	return best

func _open_portal(at: Vector2) -> void:
	SkillFX.burst(fx_parent(), at, Color(0.75, 0.55, 1.0), 18, 200.0)
	if summon_portal_scene == null:
		return
	var portal := summon_portal_scene.instantiate() as Node2D
	fx_parent().add_child(portal)
	portal.global_position = at
	var full := portal.scale
	portal.scale = full * 0.1
	var tween := portal.create_tween()
	tween.tween_property(portal, "scale", full, summon_portal_time * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(summon_portal_time * 0.6)
	tween.tween_property(portal, "modulate:a", 0.0, 0.5)
	tween.tween_callback(portal.queue_free)

func _summon(scene: PackedScene, at: Vector2) -> void:
	var enemy := scene.instantiate() as Enemy
	if enemy == null:
		return
	get_parent().add_child(enemy)
	enemy.global_position = at
	_summoned.append(enemy)
	SkillFX.burst(fx_parent(), at, Color(0.75, 0.55, 1.0), 24, 260.0)

# mata os invocados e tudo que nasceu deles na sala (filhos do slime), sem drop nem divisão
func _kill_summons() -> void:
	var targets: Array = _summoned.duplicate()
	for node in get_parent().get_children():
		if node is Enemy and node != self and not node in targets:
			targets.append(node)
	for enemy in targets:
		if is_instance_valid(enemy) and enemy.state != State.DEAD:
			if "split_generation" in enemy:
				enemy.split_generation = enemy.max_splits
			enemy.drop_table = null
			enemy.health.take_damage(enemy.health.health + 100000)
	_summoned.clear()

# ==============================================================================
# CRISTAIS DE ANCORAGEM (fase 3)
# ==============================================================================
func _spawn_crystals() -> void:
	for point in get_tree().get_nodes_in_group("boss_crystal_point"):
		var crystal := BossCrystal.spawn(fx_parent(), (point as Node2D).global_position, crystal_health)
		crystal.destroyed.connect(_on_crystal_destroyed.bind(crystal))
		_crystals.append(crystal)
	if not _crystals.is_empty():
		_crystal_bubble = ShieldBubble.new()
		_crystal_bubble.name = "CrystalShield"
		_crystal_bubble.color = crystal_shield_color
		ShieldBubble._fit(_crystal_bubble, self)
		add_child(_crystal_bubble)

func _on_crystal_destroyed(crystal: BossCrystal) -> void:
	_crystals.erase(crystal)
	_window_timer = crystal_window
	fx.flash(Color(0.6, 1.4, 2.0), 0.4)
	if _crystals.is_empty() and is_instance_valid(_crystal_bubble):
		_crystal_bubble._break()
		_crystal_bubble = null

## Defesa alta enquanto houver cristal de pé, fora da janela aberta por um cristal quebrado
func is_anchored() -> bool:
	return not _crystals.is_empty() and _window_timer <= 0.0

func _update_crystal_defense(delta: float) -> void:
	_window_timer = maxf(_window_timer - delta, 0.0)
	if is_instance_valid(_crystal_bubble):
		_crystal_bubble.visible = is_anchored()

func _exit_tree() -> void:
	super()
	for crystal in _crystals: # os cristais ficam no "projectiles" do World
		if is_instance_valid(crystal):
			crystal.queue_free()

## Onde pendurar efeitos e projéteis: o nó "projectiles" do World (escala 1, a chunk tem escala 5)
func fx_parent() -> Node:
	var node := get_tree().get_first_node_in_group("projectiles")
	return node if node else get_parent()

func _say(index: int) -> void:
	if index >= 0 and index < phase_lines.size() and phase_lines[index] != "":
		Events.boss_line.emit(phase_lines[index])

# ==============================================================================
# DANO, STUN E IMUNIDADES
# ==============================================================================
func take_damage(amount: int) -> void:
	if _transitioning:
		return
	var mult := damage_taken_mult
	if is_anchored():
		mult *= crystal_damage_mult
	if state == State.STUN:
		mult *= stagger_damage_mult
	health.take_damage(maxi(roundi(amount * mult), 1))

## Pulso temporal (item_data.gd): teto do dano no boss
func pulse_damage_cap() -> int:
	return maxi(roundi(health.max_health * pulse_damage_cap_ratio), 1)

## Stun de fora (mordida do lobo, golpes): o boss não para
func stun(_duration: float) -> void:
	pass

## Restringir: imune (restrain_immune), e nenhum outro congelamento pega
func freeze(_duration: float) -> void:
	pass

## Atordoado de verdade: só pela própria Investida (bateu na parede)
func stagger(duration: float) -> void:
	if state == State.DEAD or _transitioning:
		return
	super.stun(duration)

func _on_died() -> void:
	_phase_timer.stop()
	_summon_serial += 1
	_kill_summons()
	Events.boss_defeated.emit()
	SkillFX.burst(fx_parent(), global_position, Color(0.75, 0.55, 1.0), 48, 420.0)
	super()
