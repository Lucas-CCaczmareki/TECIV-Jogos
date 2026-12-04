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

enum State { FOLLOW, COMMANDED, ATTACK, HOLD, DEAD }

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var state: State = State.FOLLOW # permite deixar o companion parado (HOLD) pelo Inspector pra testar

@export_group("Seguir")
@export var follow_distance: float = 120.0
@export_range(0.5, 3.0, 0.1) var teleport_distance_screens: float = 0.5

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
signal command_cooldown_started(duration: float)
signal skills_changed # equipped_skills foi relida do Game (a HUD do menu refaz os botões)

# ==============================================================================
# ESTADO
# ==============================================================================
var is_running := false
var _state_before_command: State = State.FOLLOW
var _moved_in_command := false # se foi movido no menu, fica onde foi deixado ao fechar
var _hold_marker: Polygon2D
var _recall_hint: InteractionPrompt
var _hold_time := 0.0
var _alerted_enemies := {} # ids dos inimigos em alerta (Events.enemy_alerted/calmed)
var _attack_target: Node2D # alvo da ordem de ataque (null = golpeia na direção _attack_direction)
var _attack_direction := Vector2.DOWN
var _attack_timer := 0.0 # tempo (real) restante pra alcançar o alvo
var _swinging := false

# ==============================================================================
# NÓS
# ==============================================================================
@onready var sprite: DirectionalSprite = $Sprite
@onready var player: CharacterBody2D = get_tree().get_first_node_in_group("player")
@onready var hitbox: Hitbox = $Hitbox
@onready var command_controller: WolfCommandController = $WolfCommandController

const PROMPT_SCENE := preload("res://scenes/ui/InteractionPrompt.tscn")

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super() # conecta o signal do died no método
	_setup_navigation() # Character: agente da malha + modo flutuante
	nav_agent.target_desired_distance = 16.0
	if not Events.room_started.is_connected(_on_room_started):
		Events.room_started.connect(_on_room_started)
	_create_hold_marker()
	Events.enemy_alerted.connect(_on_enemy_alerted)
	Events.enemy_calmed.connect(_on_enemy_calmed)
	sprite.action_finished.connect(_on_action_finished)
	_load_skills()
	Events.wolf_skills_changed.connect(_load_skills)
	sprite.frame_changed.connect(_on_sprite_frame_changed)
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

	match state:
		State.FOLLOW:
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
	if distance > _teleport_distance():
		summon_to_player()
		return

	if distance > follow_distance:
		move_velocity = _nav_velocity(player.global_position, _move_speed(distance))
	else:
		is_running = false
		move_velocity = Vector2.ZERO # para de se mover

# menu aberto: WASD move o lobo (correr com o sprint). Sem malha: o jogador desvia das paredes
func _move_by_input() -> void:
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

func _teleport_distance() -> float:
	var screen_size := get_viewport_rect().size
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera != null and camera.zoom.x > 0.0 and camera.zoom.y > 0.0:
		screen_size /= camera.zoom
	return screen_size.length() * teleport_distance_screens

# ==============================================================================
# ORDENS
# ==============================================================================
# chamados pelo WolfCommandController ao abrir/fechar o menu
func start_command() -> void:
	if state == State.DEAD:
		return
	_state_before_command = State.HOLD if state == State.HOLD else State.FOLLOW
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
	return state == State.COMMANDED or state == State.ATTACK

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
	state = State.ATTACK
	return true

func _update_attack() -> void:
	if _swinging:
		move_velocity = Vector2.ZERO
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

func _finish_attack() -> void:
	_cancel_attack()
	if state == State.ATTACK:
		state = State.COMMANDED

func _cancel_attack() -> void:
	if _swinging:
		sprite.cancel_action()
	hitbox.rotation = 0.0
	sprite.rotation = 0.0 # volta a orientação normal fora do golpe
	_swinging = false
	_attack_target = null
	hitbox.disable()
	move_velocity = Vector2.ZERO

func follow() -> void:
	if state == State.DEAD:
		return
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

func summon_to_player() -> void:
	if not is_instance_valid(player) or state == State.DEAD:
		return

	var direction := player.velocity.normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	global_position = player.global_position + direction * minf(follow_distance * 0.5, 64.0)
	move_velocity = Vector2.ZERO
	_has_path_target = false
	is_running = false

# sala começou (a porta vai fechar): o lobo vai junto, mesmo se estava parado
func _on_room_started(_room_id: StringName) -> void:
	summon_to_player()
	follow()

# ==============================================================================
# COMBATE (percepção dos inimigos, via Events)
# ==============================================================================
func in_combat() -> bool:
	return not _alerted_enemies.is_empty()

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
		if _recall_hint.visible:
			_recall_hint.set_shown(false)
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
		info.append({"name": skill.display_name, "cost": skill.cost, "icon": skill.icon, "needs_target": skill.needs_target})
	return info

func get_skill(index: int) -> WolfSkill:
	if index < 0 or index >= equipped_skills.size():
		return null
	return equipped_skills[index]

# ==============================================================================
# STUN
# ==============================================================================
# atordoado no meio de um golpe ou skill: a ação é interrompida. Sem isso o sprite ficava
# pausado numa ação travada (play_move não sobrescreve) e o action_finished nunca chegava:
# o lobo travava no uivo/golpe pra sempre
func stun(duration: float) -> void:
	super(duration)
	if not is_stunned():
		return
	if state == State.ATTACK or _swinging:
		_finish_attack()
	sprite.cancel_action()
	sprite.rotation = 0.0

# ==============================================================================
# MORTE
# ==============================================================================
func _on_died() -> void:
	_cancel_attack()
	state = State.DEAD
	move_velocity = Vector2.ZERO
	sprite.pause()
