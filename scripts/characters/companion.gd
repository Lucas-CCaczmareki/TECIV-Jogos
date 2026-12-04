extends Character
class_name Companion

# Lobo (TDD 08). Herda de Character (vida, empurrão, modificadores, take_damage) e usa a
# navegação pela malha da Character, como os inimigos. Fora do menu, age sozinho: segue o jogador.
#
# Estados:
#   FOLLOW    padrão: segue o jogador pela malha
#   COMMANDED ordem de movimento (Q + clique): vai até o ponto, espera e volta a seguir
#   ATTACK    TODO: golpe com Hitbox; volta pro COMMANDED ao terminar
#   HOLD      fica parado até receber outra ordem (persiste depois que o menu fecha)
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

@export_group("Comando")
## Vínculo gasto por uso do comando (uma vez por abertura do Q). A regeneração é a recarga
@export var command_cost: float = 100.0
@export var command_stay_duration: float = 2.0 # tempo parado no ponto antes de voltar a seguir

@export_group("Skills")
## TODO (TDD 08): o jogador equipa 2 skills (3 com a Runa extra) no inventário.
## Por enquanto são só ids; quando existirem, viram Resources com custo/efeito.
@export var equipped_skills: Array[StringName] = [&"taunt", &"swap", &"protect"]
@export var skill_costs := {&"taunt": 40.0, &"restrain": 50.0, &"swap": 30.0, &"protect": 60.0}
@export_group("")

@export var weapon_pivot: WeaponPivot
@export var weapon_scene: PackedScene

# ==============================================================================
# SIGNALS
# ==============================================================================
signal command_cooldown_started(duration: float)

# ==============================================================================
# ESTADO
# ==============================================================================
var command_target := Vector2.ZERO
var _command_stay_timer := 0.0
var _command_used := false # já gastou Vínculo nesta abertura do menu
var is_running := false

# ==============================================================================
# NÓS
# ==============================================================================
@onready var sprite: DirectionalSprite = $Sprite
@onready var player: CharacterBody2D = get_tree().get_first_node_in_group("player")
@onready var atk_sfx: AudioStreamPlayer = $AttackSound

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	super() # conecta o signal do died no método
	_setup_navigation() # Character: agente da malha + modo flutuante
	nav_agent.target_desired_distance = 16.0
	if not Events.room_started.is_connected(_on_room_started):
		Events.room_started.connect(_on_room_started)
	# TODO: não tá funcionando, vou ter que arrumar. Enfim, ver oq tem que fazer agr
	# acho que o principal é começar a focar nos scripts dos personagens ou das atk scenes
	# e fazer as classes separadinhas direito

	#var weapon := weapon_scene.instantiate()
	#weapon_pivot.add_child(weapon)
	#weapon_pivot.set_aim(player.global_position)
	#weapon_pivot.set_aim(get_global_mouse_position())

# saiu do menu depois de usar: a regeneração volta e a recarga começa a contar.
# No _process pra funcionar mesmo se o lobo estiver stunado
func _process(_delta: float) -> void:
	if _command_used and not Input.is_action_pressed("wolf_menu"):
		_command_used = false
		stamina.regen_paused = false
		command_cooldown_started.emit(stamina.time_until(command_cost))

# ==============================================================================
# MOVIMENTO (máquina de estados)
# ==============================================================================
# TODO: collision shape should change depending on which animation the companion is having
# TODO: o weapon pivot também vai ter que mudar dependendo de pra que lado o companion tá
func _update_movement(delta: float) -> void:
	if state == State.DEAD:
		move_velocity = Vector2.ZERO
		return

	if is_stunned():
		move_velocity = Vector2.ZERO
		sprite.pause()
		return

	_handle_command_input()

	match state:
		State.FOLLOW:
			_follow_player()
		State.COMMANDED:
			_move_to_command_target(delta)
		State.ATTACK:
			move_velocity = Vector2.ZERO # TODO: golpe com Hitbox (TDD 08)
		State.HOLD:
			move_velocity = Vector2.ZERO

	sprite.update_facing(move_velocity)
	sprite.play_move(move_velocity != Vector2.ZERO, is_running)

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

func _move_to_command_target(delta: float) -> void:
	move_velocity = _nav_velocity(command_target, _move_speed(global_position.distance_to(command_target)))
	if move_velocity != Vector2.ZERO:
		return
	is_running = false

	# chegou (ou o ponto é inalcançável): espera e volta a seguir
	_command_stay_timer -= delta
	if _command_stay_timer <= 0.0:
		follow()

# longe do alvo corre (run_* e mais rápido); perto volta pro walk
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
func _handle_command_input() -> void:
	# Consulta as ações diretamente para o comando funcionar mesmo se outro nó consumir o evento do clique.
	if not Input.is_action_pressed("wolf_menu") or not Input.is_action_just_pressed("fire"):
		return

	if not _command_used:
		if not stamina.spend(command_cost):
			return # ainda recarregando
		_command_used = true
		stamina.regen_paused = true

	command_to(get_global_mouse_position())

# vai até um ponto do mapa (o mais próximo dentro da malha, se clicar numa parede)
func command_to(point: Vector2) -> void:
	if state == State.DEAD:
		return
	command_target = point
	if nav_agent and NavigationServer2D.map_get_iteration_id(nav_agent.get_navigation_map()) > 0:
		command_target = NavigationServer2D.map_get_closest_point(nav_agent.get_navigation_map(), point)
	_command_stay_timer = command_stay_duration
	_has_path_target = false # rota nova
	state = State.COMMANDED

func follow() -> void:
	if state == State.DEAD:
		return
	_has_path_target = false
	state = State.FOLLOW

func hold() -> void:
	if state == State.DEAD:
		return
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

func _on_room_started(_room_id: StringName) -> void:
	summon_to_player()

# ==============================================================================
# SKILLS (TDD 08) — STUBS
# O WolfCommandController (menu com câmera lenta) vai chamar use_skill(i) pela tecla ou botão.
# ==============================================================================
## Custo da skill mais barata equipada: o menu só abre se houver Vínculo pra ela
func cheapest_skill_cost() -> float:
	var cheapest := INF
	for skill in equipped_skills:
		cheapest = minf(cheapest, skill_costs.get(skill, INF))
	return cheapest

func use_skill(index: int) -> bool:
	if state == State.DEAD or index < 0 or index >= equipped_skills.size():
		return false
	var skill := equipped_skills[index]
	if not stamina.spend(skill_costs.get(skill, 0.0)):
		return false
	match skill:
		&"taunt": _skill_taunt()
		&"restrain": _skill_restrain()
		&"swap": _skill_swap()
		&"protect": _skill_protect()
	return true

# Atrair: define taunt_target = self nos inimigos com visão, por alguns segundos
func _skill_taunt() -> void:
	push_warning("TODO: skill Atrair")

# Restringir: modo de mira; alvo válido recebe freeze(t). Bosses são imunes
func _skill_restrain() -> void:
	push_warning("TODO: skill Restringir")

# Trocar posição: troca global_position com o jogador
func _skill_swap() -> void:
	push_warning("TODO: skill Trocar posição")

# Proteger: add_shield(percentual da vida, duração) no lobo e no jogador
func _skill_protect() -> void:
	push_warning("TODO: skill Proteger")

# ==============================================================================
# MORTE
# ==============================================================================
func _on_died() -> void:
	state = State.DEAD
	move_velocity = Vector2.ZERO
	sprite.pause()
