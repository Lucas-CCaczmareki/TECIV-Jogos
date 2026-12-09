extends Character
class_name Companion

# Lobo (TDD 08). Herda de Character (vida, empurrão, modificadores, take_damage) e usa a
# navegação pela malha da Character, como os inimigos. Fora do menu, age sozinho: segue o jogador.
#
# Estados:
#   FOLLOW    padrão: segue o jogador pela malha
#   COMMANDED menu do lobo aberto (WolfCommandController): o jogador move o lobo com WASD
#   ATTACK    ordem do menu: vai até o alvo (inimigo ou alavanca) e golpeia com o Hitbox;
#             volta pro COMMANDED ao terminar
#   HOLD      fica parado até ser chamado (C). Entra ao fechar o menu se o lobo foi movido nele.
#             Só fora de combate: se algum inimigo estiver alerta, o lobo volta a seguir
#   DEAD      parado; o World decide se é game over (vidas conectadas)
#
# Além dos estados: esquiva (dodge(): no menu, gastando Vínculo, e pela IA), teleporte seguro
# (só sem caminho até o jogador, chamado com C, ou ao começar uma sala) e anti-prender (volta pra
# malha se ficar dentro de parede ou fora do mapa).
#
# IA autônoma (WolfBrain, filho, PLAN E9): em combate e com o lobo livre (FOLLOW), ela decide o
# que fazer (morder, esquivar, proteger, flanquear, recuar, reagrupar) pela API "ai_*" abaixo.
# A mordida da IA usa o estado ATTACK com _attack_by_ai (volta pro FOLLOW, não pro COMMANDED).

enum State { FOLLOW, COMMANDED, ATTACK, HOLD, DEAD }

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var state: State = State.FOLLOW # permite deixar o companion parado (HOLD) pelo Inspector pra testar

@export_group("Seguir")
@export var follow_distance: float = 120.0

# O lobo nunca teleporta sozinho por distância: corre pela malha. Só teleporta quando
# não existe caminho (chamado com C), ao começar uma sala e quando fica preso
@export_group("Teleporte e anti-prender")
## Distâncias (dos pés do jogador) testadas pra reaparecer, em ordem de preferência
@export var summon_distances: Array[float] = [80.0, 120.0, 160.0, 50.0]
## Pés mais longe que isso da malha = preso (dentro da parede ou fora do mapa)
@export var stuck_off_mesh_distance: float = 40.0
## Tentando andar sem sair do lugar por tanto tempo: recalcula a rota (e se solta, se preciso)
@export var stuck_no_progress_time: float = 1.5
## Sem caminho até o jogador por tanto tempo: mostra "Chamar [C]"
@export var unreachable_hint_delay: float = 1.5

@export_group("Corrida")
## Corre quando o alvo (jogador ou ponto da ordem) está mais longe que isso
@export var run_start_distance: float = 320.0
## Volta a andar quando chega mais perto que isso (menor que o start, pra não ficar alternando)
@export var run_stop_distance: float = 200.0
@export var run_speed_mult: float = 2.5

@export_group("Parado (HOLD)")
## Marcador sobre a cabeça enquanto o lobo está em HOLD
@export var hold_marker_offset := Vector2(0, -78)
@export var hold_marker_size := 2.0 # escala do triângulo
@export var hold_marker_color := Color(0.5, 0.93, 1.0) # mesma cor do Vínculo
## Depois de tanto tempo parado, mostra "Chamar [C]" sobre o lobo
@export var recall_hint_delay := 10.0

@export_group("Ataque")
## Custo de Vínculo de cada ordem de ataque no menu
@export var attack_cost: float = 40.0
## Distância (dos pés até o alvo) em que o lobo para de andar e golpeia
@export var attack_reach: float = 90.0
## Quão à frente dos pés fica o Hitbox durante o golpe
@export var attack_hit_offset: float = 42.0
## Frame da animação attack_* em que a mordida acerta
@export var attack_hit_frame: int = 2
## Desiste de alcançar o alvo depois de tanto tempo (real)
@export var attack_give_up_time: float = 3.0

# Esquiva (no menu, gasta Vínculo; a IA pode chamar dodge() também). Como a do Player:
# i-frames, atravessa inimigos, ignora empurrão e passa por cima do esgoto (airborne).
# Distância, duração (tempo real no menu), janelas e corpos atravessados ficam no nó
# DodgeComponent do Companion.tscn
@export_group("Esquiva")
## Custo de Vínculo de cada esquiva no menu
@export var dodge_cost: float = 60.0
## Quanto o sprite some durante a esquiva (0 = nada, 1 = invisível)
@export_range(0.0, 1.0) var dodge_fade: float = 0.65

@export_group("Skills")
var equipped_skills: Array[WolfSkill] = []
## O jogador equipa 2 skills (3 com a Runa extra) no inventário (TDD 08); o estado fica no Game.
## Cada skill é um WolfSkill (resources/wolf_skills/), na ordem das teclas 1, 2, 3
##
## Ajuste de cada skill (custo, duração, alcance...). Os valores ficam no .tres da skill
## (resources/wolf_skills/), então valem pra todo lugar que usa ela (menu, inventário)
@export var swap_skill: WolfSkill = preload("res://resources/wolf_skills/swap.tres")
@export var taunt_skill: WolfSkill = preload("res://resources/wolf_skills/taunt.tres")
@export var restrain_skill: WolfSkill = preload("res://resources/wolf_skills/restrain.tres")
@export var protect_skill: WolfSkill = preload("res://resources/wolf_skills/protect.tres")
@export_group("Animação")
## Na diagonal o lobo usa o sprite lateral; abaixo dessa fração de X (0-1) usa cima/baixo
@export_range(0.0, 0.7) var facing_min_lateral: float = 0.2
## Só vira o sprite com velocidade acima dessa fração da normal: empurrões e deslizes
## pequenos (encostado num inimigo, por exemplo) não ficam trocando o lado a cada frame
@export_range(0.0, 1.0) var facing_min_speed: float = 0.2
@export_group("")

# ==============================================================================
# SIGNALS
# ==============================================================================
signal dodge_started
signal dodge_ended
signal command_cooldown_started(duration: float)
signal attack_finished(interrupted: bool) # ordem de ataque acabou; interrupted: stun ou queda (a fila do menu é descartada)
signal skills_changed # equipped_skills foi relida do Game (a HUD do menu refaz os botões)

# ==============================================================================
# ESTADO
# ==============================================================================
var is_running := false
# no ar durante a esquiva: o esgoto não pega (SewerHazard lê isso)
var airborne: bool:
	get:
		return dodge_component.airborne
	set(value):
		dodge_component.airborne = value
var _state_before_command: State = State.FOLLOW
var _moved_in_command := false # se foi movido no menu, fica onde foi deixado ao fechar
var _hold_marker: Polygon2D
var _recall_hint: InteractionPrompt
var _hold_time := 0.0
var _alerted_enemies := {} # ids dos inimigos em alerta (Events.enemy_alerted/calmed)
var _attack_target: Node2D # alvo da ordem de ataque (null = golpeia na direção _attack_direction)
var _move_order := false # a ordem é só ir até _move_point (Atrair), sem golpe
var _move_point := Vector2.ZERO
## Menu fechado e cumprindo a fila de ordens (WolfCommandController): sem WASD nem IA
var executing_orders := false
var _attack_direction := Vector2.DOWN
var _attack_timer := 0.0 # tempo (real) restante pra alcançar o alvo
var _attack_by_ai := false # a mordida atual é da IA (não é ordem do menu)
var _ai_on := false # a IA estava no controle no último frame
var _swinging := false
var _stuck_check_timer := 0.0
# chunk recém-carregada: a malha ainda está vazia (ou é a da chunk anterior) por alguns frames
const NAV_SETTLE_TIME := 0.5
var _progress_timer := 0.0
var _progress_origin := Vector2.ZERO # onde estava no começo da janela de "sem progresso"
var _unreachable_time := 0.0 # seguindo sem caminho até o jogador
var is_dodging: bool:
	get:
		return dodge_component.is_dodging
var _dodge_trail: CPUParticles2D

# ==============================================================================
# NÓS
# ==============================================================================
@onready var sprite: DirectionalSprite = $Sprite
@onready var player: CharacterBody2D = get_tree().get_first_node_in_group("player")
@onready var hitbox: Hitbox = $Hitbox
@onready var command_controller: WolfCommandController = $WolfCommandController
@onready var brain: WolfBrain = get_node_or_null("WolfBrain")

const PROMPT_SCENE := preload("res://scenes/ui/InteractionPrompt.tscn")

var _base_max_bond := 0.0

# Elo reforçado: barra de Vínculo maior
func _apply_permanents(fill := false) -> void:
	set_modifier("bond_mult", Game.permanent_mult(&"bond_mult"))
	stamina.set_max(_base_max_bond * modifiers["bond_mult"], fill)

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super() # conecta o signal do died no método
	_setup_navigation() # Character: agente da malha + modo flutuante
	nav_agent.target_desired_distance = 16.0
	# sem esperar, o anti-prender achava que o lobo estava fora do mapa e teleportava ele pra longe
	_stuck_check_timer = NAV_SETTLE_TIME
	Events.chunk_changed.connect(_on_chunk_changed)
	if not Events.room_started.is_connected(_on_room_started):
		Events.room_started.connect(_on_room_started)
	_create_hold_marker()
	Events.enemy_alerted.connect(_on_enemy_alerted)
	Events.enemy_calmed.connect(_on_enemy_calmed)
	hitbox.source_group = &"companion" # mordida conta pro aggro do inimigo
	sprite.action_finished.connect(_on_action_finished)
	_load_skills()
	Events.wolf_skills_changed.connect(_load_skills)
	_base_max_bond = stamina.max_stamina
	_apply_permanents(true)
	Events.permanents_changed.connect(_apply_permanents)
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	dodge_component.ended.connect(_on_dodge_ended)
	# TODO: não tá funcionando, vou ter que arrumar. Enfim, ver oq tem que fazer agr
	# acho que o principal é começar a focar nos scripts dos personagens ou das atk scenes
	# e fazer as classes separadinhas direito

	#var weapon := weapon_scene.instantiate()
	#weapon_pivot.add_child(weapon)
	#weapon_pivot.set_aim(player.global_position)
	#weapon_pivot.set_aim(get_global_mouse_position())

func _process(delta: float) -> void:
	_update_hold_marker(delta)

# ==============================================================================
# MOVIMENTO (máquina de estados)
# ==============================================================================
# TODO: collision shape should change depending on which animation the companion is having
# TODO: o weapon pivot também vai ter que mudar dependendo de pra que lado o companion tá
func _update_movement(_delta: float) -> void:
	if state == State.DEAD:
		move_velocity = Vector2.ZERO
		return

	if is_stunned():
		move_velocity = Vector2.ZERO
		sprite.pause()
		return

	if is_dodging:
		_update_dodge(_delta)
		return

	_check_stuck(_delta)
	var ai_on := _update_ai(_delta)

	match state:
		State.FOLLOW:
			if ai_on:
				brain.act(_delta) # em combate: a IA decide (seguir o jogador só depois do C)
			else:
				_follow_player()
		State.COMMANDED:
			_move_by_input()
		State.ATTACK:
			_update_attack()
		State.HOLD:
			move_velocity = Vector2.ZERO

	_update_facing()
	sprite.play_move(move_velocity != Vector2.ZERO, is_running)
	_sync_animation_speed()

# diagonal = sprite lateral. Indo atacar, olha pro alvo (não pro deslize em volta dele)
func _update_facing() -> void:
	if state == State.ATTACK and is_instance_valid(_attack_target) and not _swinging:
		sprite.update_facing_lateral(_target_point(_attack_target) - _nav_anchor.global_position, facing_min_lateral)
		return
	var real_speed := move_velocity.length() * Engine.time_scale if _in_command() else move_velocity.length()
	if real_speed > get_speed() * facing_min_speed:
		sprite.update_facing_lateral(move_velocity, facing_min_lateral)

# a animação acompanha a velocidade real: correndo a 2.5x com a mesma cadência do walk, as patas
# "patinavam" (o lobo parecia deslizar). Também compensa a câmera lenta do menu
func _sync_animation_speed() -> void:
	if sprite.is_acting():
		sprite.speed_scale = 1.0 / Engine.time_scale # golpe/uivo em tempo real no menu
		return
	var speed := move_velocity.length()
	if speed > 0.0:
		sprite.speed_scale = speed / get_speed()
	else:
		sprite.speed_scale = 1.0 / Engine.time_scale if _in_command() else 1.0

func _follow_player() -> void:
	if not is_instance_valid(player):
		move_velocity = Vector2.ZERO
		return

	var distance: float = global_position.distance_to(player.global_position)
	if distance > follow_distance:
		move_velocity = _nav_velocity(player.global_position, _move_speed(distance))
	else:
		is_running = false
		move_velocity = Vector2.ZERO # para de se mover

	# longe e parado = a rota acabou antes do jogador (sem caminho): espera ser chamado (C)
	var stranded := distance > follow_distance * 1.5 and move_velocity == Vector2.ZERO
	_unreachable_time = _unreachable_time + get_physics_process_delta_time() if stranded else 0.0

# menu aberto: WASD move o lobo (correr com o sprint). Sem malha: o jogador desvia das paredes
func _move_by_input() -> void:
	if executing_orders:
		move_velocity = Vector2.ZERO # menu fechado: o WASD é do jogador
		is_running = false
		return
	if sprite.is_acting():
		move_velocity = Vector2.ZERO # uivo/animação de skill: termina antes de andar
		is_running = false
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input != Vector2.ZERO:
		_moved_in_command = true
	is_running = input != Vector2.ZERO and Input.is_action_pressed("sprint")
	# o lobo anda em tempo real durante a câmera lenta
	move_velocity = input * get_speed() * (run_speed_mult if is_running else 1.0) / Engine.time_scale

# longe do jogador corre (run_* e mais rápido); perto volta pro walk
func _move_speed(distance_to_target: float) -> float:
	if distance_to_target > run_start_distance:
		is_running = true
	elif distance_to_target < run_stop_distance:
		is_running = false
	return get_speed() * (run_speed_mult if is_running else 1.0)


# ==============================================================================
# ORDENS
# ==============================================================================
# chamados pelo WolfCommandController ao abrir/fechar o menu
func start_command() -> void:
	if state == State.DEAD:
		return
	if state == State.ATTACK and not _attack_by_ai:
		return # menu reaberto com a fila do menu anterior rodando: a ordem continua
	_state_before_command = State.HOLD if state == State.HOLD else State.FOLLOW
	if is_ai_attacking():
		ai_cancel_attack() # o jogador assumiu: a mordida da IA para
	if brain:
		brain.interrupt()
	_moved_in_command = false
	is_running = false
	state = State.COMMANDED

func end_command() -> void:
	sprite.speed_scale = 1.0
	if state != State.COMMANDED and state != State.ATTACK:
		return # morreu com o menu aberto
	_cancel_attack() # menu fechou no meio do golpe: o golpe é interrompido
	# movido no menu: fica onde foi deixado (fora de combate). Senão, volta ao que fazia antes
	if _moved_in_command or _state_before_command == State.HOLD:
		hold()
	else:
		follow()

func is_moving() -> bool:
	return move_velocity != Vector2.ZERO

## Skill que tirou o lobo do lugar (ex: Trocar posição): ao fechar o menu, fica onde está
func mark_moved_in_command() -> void:
	if state == State.COMMANDED:
		_moved_in_command = true

# ordens do menu (COMMANDED e as que voltam pra ele) andam em tempo real
func _in_command() -> bool:
	return state == State.COMMANDED or (state == State.ATTACK and not _attack_by_ai)

func follow() -> void:
	if state == State.DEAD:
		return
	if is_ai_attacking():
		ai_cancel_attack()
	_has_path_target = false
	state = State.FOLLOW

func hold() -> void:
	if state == State.DEAD:
		return
	if in_combat():
		follow() # em combate o lobo não fica parado pra trás
		return
	_hold_time = 0.0
	state = State.HOLD
	move_velocity = Vector2.ZERO
	is_running = false

# ==============================================================================
# ATAQUE (ordem do menu)
# ==============================================================================
## target: inimigo ou alavanca sob o cursor (pode ser null). Sem alvo, golpeia na direção de point.
## Quem chama (WolfCommandController) já cobrou o Vínculo
func order_attack(target: Node2D, point: Vector2) -> bool:
	if state != State.COMMANDED:
		return false
	_attack_target = target
	_attack_direction = point - _nav_anchor.global_position
	if _attack_direction == Vector2.ZERO:
		_attack_direction = Vector2.DOWN
	_attack_timer = attack_give_up_time
	_has_path_target = false
	_moved_in_command = true # foi até o alvo: ao fechar o menu, fica por ali (HOLD)
	_attack_by_ai = false
	state = State.ATTACK
	return true

func _update_attack() -> void:
	if _swinging:
		move_velocity = Vector2.ZERO
		return
	if _move_order:
		_update_move_order()
		return
	if _attack_target == null:
		_start_swing(_attack_direction)
		return
	if not is_instance_valid(_attack_target):
		_finish_attack() # o alvo morreu no caminho
		return

	# mede dos pés do lobo até os pés do alvo: a origem do inimigo fica bem acima dos pés,
	# e vindo por baixo o corpo dele bloqueava antes do alcance (o lobo ficava empurrando)
	var to_target := _target_point(_attack_target) - _nav_anchor.global_position
	if to_target.length() <= attack_reach or _touching(_attack_target):
		_start_swing(to_target)
		return

	_attack_timer -= get_physics_process_delta_time() / Engine.time_scale
	var speed := get_speed() * run_speed_mult / Engine.time_scale # vai correndo, em tempo real
	move_velocity = _nav_velocity(_target_point(_attack_target), speed) # rota até os pés do alvo
	if move_velocity == Vector2.ZERO and nav_agent.is_navigation_finished():
		# o alvo está fora da malha (encostado numa parede, onde a malha encolhe):
		# a rota acaba antes do alcance, então o resto do caminho é em linha reta
		move_velocity = to_target.normalized() * speed
	is_running = move_velocity != Vector2.ZERO
	if _attack_timer <= 0.0:
		_finish_attack() # não alcançou (sem caminho): desiste sem golpear

## Ordem de ir até point (Atrair: depois do uivo). Usa o estado ATTACK, sem golpe: ao chegar
## avisa attack_finished como um ataque, e a fila segue
func order_move(point: Vector2) -> bool:
	if state != State.COMMANDED:
		return false
	_attack_target = null
	_move_order = true
	_move_point = point
	# vai custe o que custar (stun e empurrão não param, ver stun/apply_knockback): o tempo
	# limite é só a rede de segurança se a rota travar, proporcional à distância
	var run_speed := get_speed() * run_speed_mult
	_attack_timer = attack_give_up_time * 2.0 + 3.0 * _nav_anchor.global_position.distance_to(point) / maxf(run_speed, 1.0)
	_has_path_target = false
	_moved_in_command = true
	_attack_by_ai = false
	state = State.ATTACK
	return true

func _update_move_order() -> void:
	if sprite.is_acting():
		move_velocity = Vector2.ZERO # uivando
		is_running = false
		return
	var to_point := _move_point - _nav_anchor.global_position
	_attack_timer -= get_physics_process_delta_time() / Engine.time_scale
	if to_point.length() <= 16.0 or _attack_timer <= 0.0:
		_finish_attack()
		return
	var speed := get_speed() * run_speed_mult / Engine.time_scale
	move_velocity = _nav_velocity(_move_point, speed)
	if move_velocity == Vector2.ZERO and nav_agent.is_navigation_finished():
		move_velocity = to_point.normalized() * speed
	is_running = true

# ponto do alvo que conta pro alcance: os pés (FeetShape) se tiver, senão a origem
func _target_point(target: Node2D) -> Vector2:
	var feet := target.get_node_or_null("FeetShape") as Node2D
	return feet.global_position if feet else target.global_position

# encostou no alvo no último move_and_slide (o corpo dele está no caminho)
func _touching(target: Node2D) -> bool:
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_collider() == target:
			return true
	return false

func _start_swing(direction: Vector2) -> void:
	_swinging = true
	move_velocity = Vector2.ZERO
	is_running = false
	sprite.update_facing(direction)
	_aim_sprite(direction)
	# retângulo à frente dos pés, girado na direção do golpe
	hitbox.global_position = _nav_anchor.global_position + direction.normalized() * attack_hit_offset
	hitbox.global_rotation = direction.angle()
	sprite.play_action("attack", true)

# gira o sprite em direção ao alvo durante o golpe (mesma ideia do Slime._aim_at_target).
# O lobo tem animação pra 4 lados, então só gira o que sobra entre a direção do golpe
# e o lado escolhido (no máximo 45°): assim ele nunca fica de cabeça pra baixo
func _aim_sprite(direction: Vector2) -> void:
	var facing_axis: Vector2 = {
		"right": Vector2.RIGHT, "left": Vector2.LEFT, "up": Vector2.UP, "down": Vector2.DOWN,
	}[sprite.facing]
	sprite.rotation = facing_axis.angle_to(direction)

# a mordida só acerta a partir do frame do impacto
func _on_sprite_frame_changed() -> void:
	if _swinging and sprite.frame == attack_hit_frame:
		hitbox.enable()

func _on_action_finished(action: String) -> void:
	if action == "attack" and _swinging:
		_finish_attack()

func _finish_attack(interrupted := false) -> void:
	if _attack_by_ai:
		ai_cancel_attack() # mordida da IA: volta a seguir, sem mexer na fila do menu
		return
	var was_attacking := state == State.ATTACK
	_cancel_attack()
	if state == State.ATTACK:
		state = State.COMMANDED
	if was_attacking:
		attack_finished.emit(interrupted)

func _cancel_attack() -> void:
	if _swinging:
		sprite.cancel_action()
	hitbox.rotation = 0.0
	sprite.rotation = 0.0 # volta a orientação normal fora do golpe
	_swinging = false
	_attack_target = null
	_move_order = false
	hitbox.disable()
	move_velocity = Vector2.ZERO

# ==============================================================================
# TELEPORTE (chamar com C, início de sala, queda no esgoto)
# ==============================================================================
## C (wolf_recall): volta a seguir. Só teleporta se não existir caminho até o jogador
func recall() -> void:
	if state == State.DEAD:
		return
	follow()
	if brain and in_combat():
		brain.force_recall() # em combate: volta e fica um tempo com o jogador antes de agir
	if not can_reach_player():
		var zone := NoTeleportZone.blocking(get_tree(), self, player)
		if zone != null: # trecho que o lobo tem que passar andando
			if zone.blocked_notice != "":
				Events.progress_notice.emit(zone.blocked_notice)
			return
		summon_to_player(true)

## Teleporta pra perto do jogador, num ponto da malha alcançável a pé a partir dele
## (nunca dentro de parede nem nas ilhas de chão fora do mapa)
func summon_to_player(with_fx := false) -> void:
	if not is_instance_valid(player) or state == State.DEAD:
		return
	var player_feet := _feet_of(player)
	var dest = _safe_point_near(player_feet)
	if dest == null:
		# malha ainda não montou (início da chunk): do lado do jogador, pra onde ele anda.
		# Se cair numa parede, o anti-prender corrige assim que a malha existir
		var direction := player.velocity.normalized()
		if direction == Vector2.ZERO:
			direction = Vector2.RIGHT
		dest = player_feet + direction * minf(follow_distance * 0.5, 64.0)
	_teleport_feet_to(dest, with_fx)

## Existe caminho pela malha dos pés do lobo até o jogador
func can_reach_player() -> bool:
	if not is_instance_valid(player) or not _nav_ready():
		return true # sem malha, não dá pra saber: não teleporta à toa
	var map := nav_agent.get_navigation_map()
	var goal := NavigationServer2D.map_get_closest_point(map, _feet_of(player))
	var path := NavigationServer2D.map_get_path(map, _nav_anchor.global_position, goal, true)
	return not path.is_empty() and path[path.size() - 1].distance_to(goal) <= 16.0

## Caiu num perigo (esgoto): volta pra um ponto seguro perto de point, com efeito.
## Se estava sendo controlado no menu, continua no menu
func fall_to(point: Vector2) -> void:
	if state == State.DEAD:
		return
	if state == State.ATTACK:
		_finish_attack(true)
	_end_dodge()
	var dest = _safe_point_near(point)
	_teleport_feet_to(dest if dest != null else point, true)
	if state == State.COMMANDED:
		_moved_in_command = true
	elif state != State.HOLD:
		follow()

# sala começou (a porta vai fechar): o lobo vai junto, mesmo se estava parado.
# Espera a malha ser refeita com a porta fechada, senão o "alcançável" ainda incluiria
# o lado de fora da porta
func _on_room_started(_room_id: StringName) -> void:
	follow()
	if not _nav_ready():
		summon_to_player()
		return
	var map := nav_agent.get_navigation_map()
	var iteration := NavigationServer2D.map_get_iteration_id(map)
	for i in 30: # ~0,5 s no máximo
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		if NavigationServer2D.map_get_iteration_id(map) != iteration:
			break
	if not can_reach_player() and NoTeleportZone.blocking(get_tree(), self, player) == null:
		summon_to_player()

# ==============================================================================
# POSIÇÃO SEGURA E ANTI-PRENDER
# ==============================================================================
func _nav_ready() -> bool:
	return nav_agent != null and NavigationServer2D.map_get_iteration_id(nav_agent.get_navigation_map()) != 0

func _feet_of(node: Node2D) -> Vector2:
	var feet := node.get_node_or_null("FeetShape") as Node2D
	return feet.global_position if feet else node.global_position

## Ponto da malha perto de center onde os pés do lobo cabem e que se alcança a pé a partir de
## center (o caminho não pode dar a volta numa parede). null se não achar
func _safe_point_near(center: Vector2) -> Variant:
	if not _nav_ready():
		return null
	var map := nav_agent.get_navigation_map()
	var anchor := NavigationServer2D.map_get_closest_point(map, center)
	var start_angle := (global_position - center).angle() # prefere o lado de onde o lobo está
	for dist in summon_distances:
		for i in 12:
			var wanted := anchor + Vector2.RIGHT.rotated(start_angle + TAU * i / 12.0) * dist
			var point := NavigationServer2D.map_get_closest_point(map, wanted)
			if point.distance_to(wanted) > 8.0:
				continue # cairia na parede: a malha empurrou o ponto pra longe
			if _path_connects(map, anchor, point) and not _feet_blocked(point):
				return point
	return anchor if not _feet_blocked(anchor) else null

func _path_connects(map: RID, from: Vector2, to: Vector2) -> bool:
	var path := NavigationServer2D.map_get_path(map, from, to, true)
	if path.is_empty() or path[path.size() - 1].distance_to(to) > 8.0:
		return false
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length <= from.distance_to(to) * 2.0 + 40.0

# os pés (um pouco menores, pra encostar não contar) sobrepõem parede ou outro corpo?
func _feet_blocked(point: Vector2) -> bool:
	var feet := get_node_or_null("FeetShape") as CollisionShape2D
	if feet == null or feet.shape == null:
		return false
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.transform = Transform2D(0.0, feet.global_scale * 0.8, 0.0, point)
	query.collision_mask = collision_mask
	var excluded: Array[RID] = [get_rid()]
	for body in get_collision_exceptions(): # barreiras que só seguram o jogador
		excluded.append(body.get_rid())
	query.exclude = excluded
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _teleport_feet_to(point: Vector2, with_fx := false) -> void:
	var from := _nav_anchor.global_position
	global_position += point - from
	move_velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	_has_path_target = false
	is_running = false
	_progress_origin = point
	_progress_timer = 0.0
	if with_fx and from.distance_to(point) > 1.0:
		SkillFX.burst(get_parent(), from)
		SkillFX.burst(get_parent(), point)
		SkillFX.flash(self)

# Preso: pés fora da malha (dentro de parede, fora do mapa, empurrado numa quina) ou tentando
# andar sem sair do lugar. Volta pro ponto válido mais próximo (ou pra perto do jogador)
func _check_stuck(delta: float) -> void:
	_stuck_check_timer -= delta
	if _stuck_check_timer > 0.0 or not _nav_ready():
		return
	_stuck_check_timer = 0.25
	var map := nav_agent.get_navigation_map()
	var feet := _nav_anchor.global_position
	var closest := NavigationServer2D.map_get_closest_point(map, feet)
	# no menu o jogador pode levar o lobo pra fora da malha (beirada, esgoto): aí só conta
	# estar dentro de parede. Sozinho, sair da malha já é estar preso
	var off_mesh := feet.distance_to(closest) > stuck_off_mesh_distance and not _in_command()
	if off_mesh or _feet_blocked(feet):
		_unstick(closest)
		return

	# sem progresso: só vale quando o lobo está tentando se mover sozinho (não no WASD do menu)
	var trying := move_velocity != Vector2.ZERO and (state == State.FOLLOW or state == State.ATTACK)
	if not trying or feet.distance_to(_progress_origin) > 12.0:
		_progress_origin = feet
		_progress_timer = 0.0
		return
	_progress_timer += 0.25
	if _progress_timer >= stuck_no_progress_time:
		_progress_timer = 0.0
		_has_path_target = false # rota nova
		if feet.distance_to(closest) > 4.0:
			_unstick(closest)

func _unstick(closest: Vector2) -> void:
	var dest = _safe_point_near(closest)
	if dest == null:
		summon_to_player()
	else:
		_teleport_feet_to(dest)

# ==============================================================================
# COMBATE (percepção dos inimigos, via Events)
# ==============================================================================
func in_combat() -> bool:
	return not _alerted_enemies.is_empty()

## O lobo está lutando com esse inimigo (indo morder por ordem, ou foco da IA)? Usado pelo alvo
## ponderado do inimigo
func is_fighting(enemy: Node) -> bool:
	if state == State.ATTACK and is_instance_valid(_attack_target):
		if _attack_target == enemy or _attack_target.get_parent() == enemy or _attack_target.owner == enemy:
			return true
	return brain != null and brain.focus_target == enemy

func _on_chunk_changed(_chunk_id: int) -> void:
	_stuck_check_timer = NAV_SETTLE_TIME

func _on_enemy_alerted(enemy_id: int) -> void:
	_alerted_enemies[enemy_id] = true
	if state == State.HOLD:
		follow()

func _on_enemy_calmed(enemy_id: int) -> void:
	_alerted_enemies.erase(enemy_id)

# ==============================================================================
# MARCADOR DO HOLD
# ==============================================================================
func _create_hold_marker() -> void:
	_hold_marker = Polygon2D.new()
	_hold_marker.name = "HoldMarker"
	# triângulo com contorno escuro, pra destacar em qualquer chão
	var outline := Polygon2D.new()
	outline.polygon = PackedVector2Array([Vector2(-10, -12), Vector2(10, -12), Vector2(0, 2)])
	outline.color = Color(0.03, 0.08, 0.1, 0.9)
	_hold_marker.add_child(outline)
	var fill := Polygon2D.new()
	fill.polygon = PackedVector2Array([Vector2(-7, -10), Vector2(7, -10), Vector2(0, 0)])
	fill.color = hold_marker_color
	_hold_marker.add_child(fill)
	_hold_marker.scale = Vector2.ONE * hold_marker_size
	_hold_marker.z_index = 10
	_hold_marker.visible = false
	add_child(_hold_marker)

	# "Chamar [C]": a tecla vem do InputMap
	_recall_hint = PROMPT_SCENE.instantiate() as InteractionPrompt
	_recall_hint.text = "Chamar"
	_recall_hint.action = &"wolf_recall"
	add_child(_recall_hint)

func _update_hold_marker(delta: float) -> void:
	var holding := state == State.HOLD
	_hold_marker.visible = holding
	if not holding:
		_hold_time = 0.0
		# seguindo sem caminho até o jogador: "Chamar [C]" (o C teleporta)
		var stranded := state == State.FOLLOW and _unreachable_time >= unreachable_hint_delay \
				and NoTeleportZone.blocking(get_tree(), self, player) == null # ali o C não teleporta
		if stranded != _recall_hint.visible:
			_recall_hint.position = hold_marker_offset - Vector2(0, 14.0 * hold_marker_size)
			_recall_hint.set_shown(stranded)
		return
	# flutua devagar pra chamar atenção sem poluir
	var bob := sin(Time.get_ticks_msec() / 1000.0 * 4.0) * 3.0
	_hold_marker.position = hold_marker_offset + Vector2(0, bob)

	_hold_time += delta
	if _hold_time >= recall_hint_delay and not _recall_hint.visible:
		_recall_hint.position = hold_marker_offset - Vector2(0, 14.0 * hold_marker_size)
		_recall_hint.set_shown(true)

# ==============================================================================
# SKILLS (TDD 08)
# O WolfCommandController (menu com câmera lenta) valida, cobra o Vínculo e chama skill.use().
# ==============================================================================
func _load_skills() -> void:
	# o Game guarda quais estão equipadas; o recurso vem do Inspector do lobo (mesmo id)
	var library := {}
	for skill in [swap_skill, taunt_skill, restrain_skill, protect_skill]:
		if skill:
			library[skill.id] = skill
	equipped_skills.clear()
	for skill in Game.equipped_wolf_skills():
		equipped_skills.append(library.get(skill.id, skill))
	skills_changed.emit()

## Nome e custo das skills equipadas, na ordem das teclas (pra HUD do menu)
func equipped_skill_info() -> Array:
	var info := []
	for skill in equipped_skills:
		info.append({"name": skill.display_name, "description": skill.description, "cost": skill.cost, "icon": skill.icon, "needs_target": skill.needs_target, "aims_point": skill.aims_point})
	return info

func get_skill(index: int) -> WolfSkill:
	if index < 0 or index >= equipped_skills.size():
		return null
	return equipped_skills[index]

# ==============================================================================
# IA AUTÔNOMA (WolfBrain chama; PLAN E9)
# ==============================================================================
# liga/desliga a IA conforme o estado e deixa ela decidir. true = a IA está no controle
func _update_ai(delta: float) -> bool:
	var on := brain != null and brain.is_active()
	if on:
		brain.think(delta)
	elif _ai_on:
		brain.interrupt() # menu abriu, ordem, HOLD, combate acabou...
		if not in_combat():
			brain.reset_recall()
	_ai_on = on
	return on

## Segue o jogador (o mesmo de fora de combate)
func ai_follow() -> void:
	_follow_player()

## Vai até point pela malha (corre se estiver longe). Para a stop_distance dos pés
func ai_move_to(point: Vector2, stop_distance := 16.0) -> void:
	var distance := _nav_anchor.global_position.distance_to(point)
	if distance <= stop_distance:
		move_velocity = Vector2.ZERO
		is_running = false
		return
	move_velocity = _nav_velocity(point, _move_speed(distance))

## Mordida da IA no alvo (de graça). false se o lobo não está livre
func ai_bite(target: Node2D, give_up_time: float) -> bool:
	if state != State.FOLLOW or not is_instance_valid(target) or sprite.is_acting():
		return false
	_attack_target = target
	_attack_direction = _target_point(target) - _nav_anchor.global_position
	if _attack_direction == Vector2.ZERO:
		_attack_direction = Vector2.DOWN
	_attack_timer = give_up_time
	_has_path_target = false
	_attack_by_ai = true
	state = State.ATTACK
	return true

func is_ai_attacking() -> bool:
	return state == State.ATTACK and _attack_by_ai

func is_swinging() -> bool:
	return _swinging

## Para a mordida da IA (indo até o alvo ou no golpe) e volta a seguir
func ai_cancel_attack() -> void:
	if not _attack_by_ai:
		return
	_attack_by_ai = false
	_cancel_attack()
	if state == State.ATTACK:
		state = State.FOLLOW

## A IA pode esquivar agora (livre, sem golpe/uivo em andamento)
func can_ai_dodge() -> bool:
	if is_dodging or is_stunned() or _swinging or sprite.is_acting():
		return false
	if state != State.FOLLOW and not is_ai_attacking():
		return false
	return dodge_component.can_start()

## Esquiva da IA (de graça). Indo morder, larga a mordida pra esquivar
func ai_dodge(direction: Vector2) -> bool:
	if not can_ai_dodge():
		return false
	if is_ai_attacking():
		ai_cancel_attack()
	return dodge(direction)

# ==============================================================================
# ESQUIVA
# ==============================================================================
## Esquiva na direção dada. Quem chama cobra o custo (o menu cobra Vínculo). false se não deu
func dodge(direction: Vector2) -> bool:
	if state == State.DEAD or is_dodging or is_stunned() or _swinging or sprite.is_acting():
		return false
	if state == State.ATTACK:
		return false
	if direction == Vector2.ZERO:
		direction = _facing_vector() # parado: esquiva pra onde está olhando
	if not dodge_component.start(direction):
		return false
	if state == State.COMMANDED:
		_moved_in_command = true
	sprite.update_facing_lateral(dodge_component.direction, facing_min_lateral)
	fx.set_effect(CharacterFX.FADE, dodge_fade, 0.06, true)
	SkillFX.burst(get_parent(), _nav_anchor.global_position, SkillFX.SPECTRAL, 18, 120.0)
	_start_dodge_trail()
	dodge_started.emit()
	return true

func _update_dodge(delta: float) -> void:
	# no menu a esquiva corre em tempo real (como o resto do controle do lobo): _dodge_time_factor
	move_velocity = dodge_component.step(delta)
	if not is_dodging:
		return # acabou neste frame (_on_dodge_ended já restaurou)
	is_running = true
	sprite.play_move(true, true)
	if _dodge_trail:
		_dodge_trail.speed_scale = 1.0 / Engine.time_scale

## Encerra a esquiva agora (queda, stun, morte). O fim natural também passa por _on_dodge_ended
func _end_dodge() -> void:
	dodge_component.stop()

func _on_dodge_ended() -> void:
	move_velocity = Vector2.ZERO
	is_running = false
	fx.set_effect(CharacterFX.FADE, 0.0, 0.12, true)
	SkillFX.burst(get_parent(), _nav_anchor.global_position, SkillFX.SPECTRAL, 14, 90.0)
	if _dodge_trail:
		_dodge_trail.emitting = false # as partículas que já saíram terminam sozinhas
		_dodge_trail.finished.connect(_dodge_trail.queue_free)
		_dodge_trail = null
	dodge_ended.emit()

# rastro de "vento": riscos espectrais que ficam pra trás no caminho (coordenadas do mundo)
func _start_dodge_trail() -> void:
	var streak := GradientTexture2D.new()
	streak.width = 3
	streak.height = 20
	streak.fill_from = Vector2(0.5, 0.0)
	streak.fill_to = Vector2(0.5, 1.0)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.5, Color.WHITE)
	streak.gradient = fade

	_dodge_trail = CPUParticles2D.new()
	_dodge_trail.texture = streak
	_dodge_trail.local_coords = false
	_dodge_trail.amount = 40
	_dodge_trail.lifetime = 0.35
	_dodge_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_dodge_trail.emission_sphere_radius = 26.0
	_dodge_trail.direction = -dodge_component.direction # sopra pra trás
	_dodge_trail.spread = 12.0
	_dodge_trail.gravity = Vector2.ZERO
	_dodge_trail.initial_velocity_min = 60.0
	_dodge_trail.initial_velocity_max = 140.0
	_dodge_trail.particle_flag_align_y = true # risco alinhado com o movimento
	_dodge_trail.scale_amount_min = 1.0
	_dodge_trail.scale_amount_max = 2.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(SkillFX.SPECTRAL, 0.9))
	ramp.set_color(1, Color(SkillFX.SPECTRAL, 0.0))
	_dodge_trail.color_ramp = ramp
	_dodge_trail.z_index = 5
	_dodge_trail.speed_scale = 1.0 / Engine.time_scale
	_nav_anchor.add_child(_dodge_trail)
	_dodge_trail.position = Vector2(0, -30)
	_dodge_trail.emitting = true

func _facing_vector() -> Vector2:
	return {"right": Vector2.RIGHT, "left": Vector2.LEFT, "up": Vector2.UP, "down": Vector2.DOWN}[sprite.facing]

# esquivando, ignora empurrão: DodgeComponent.ignore_knockback (Character.apply_knockback)

# no menu (câmera lenta) a esquiva corre em tempo real, como o resto do controle do lobo
func _dodge_time_factor() -> float:
	return 1.0 / Engine.time_scale if _in_command() else 1.0

# ==============================================================================
# STUN
# ==============================================================================
# com o menu aberto o stun corre em tempo real, como o Vínculo (senão dura 4x mais na câmera lenta)
func _stun_delta(delta: float) -> float:
	return delta / Engine.time_scale if _in_command() else delta

# correndo pro ponto do Atrair o empurrão não pega (vai até o ponto custe o que custar)
func apply_knockback(impulse: Vector2) -> void:
	if _move_order and state == State.ATTACK:
		return
	super(impulse)

# atordoado no meio de um golpe ou skill: a ação é interrompida. Sem isso o sprite ficava
# pausado numa ação travada (play_move não sobrescreve) e o action_finished nunca chegava:
# o lobo travava no uivo/golpe pra sempre
func stun(duration: float) -> void:
	if _move_order and state == State.ATTACK:
		return # correndo pro ponto do Atrair: não para nem atordoado
	super(duration)
	if not is_stunned():
		return
	_end_dodge()
	if state == State.ATTACK or _swinging:
		_finish_attack(true) # atordoado não ataca: a fila do menu também cai
	sprite.cancel_action()
	sprite.rotation = 0.0

# ==============================================================================
# MORTE
# ==============================================================================
func _on_died() -> void:
	if brain:
		brain.interrupt()
	_cancel_attack()
	_end_dodge()
	state = State.DEAD
	move_velocity = Vector2.ZERO
	sprite.pause()
