extends Node
class_name WolfCommandController

# Menu de comandos do lobo (TDD 08). Filho do Companion.
#
# Q abre: o tempo desacelera, o jogador fica travado e passa a controlar o lobo com WASD.
# Clique esquerdo: o lobo vai até o inimigo/alavanca sob o cursor e golpeia (gasta Vínculo).
# O "relógio" é o Vínculo: ficar no menu gasta, andar gasta mais e correr mais ainda.
# Fecha quando o Vínculo acaba, por Q de novo, por C (chamar) ou pelo close() (botão "Encerrar").
# Ao fechar: se o lobo foi movido, fica parado onde foi deixado (HOLD, só fora de combate);
# senão, mantém o que fazia. C fora do menu chama o lobo de volta (FOLLOW), sem custo.
#
# Os gastos e a câmera usam tempo real: delta / Engine.time_scale.

signal opened
signal closed
signal open_failed # Vínculo insuficiente (a HUD pode dar um aviso)
signal action_failed(message: String) # ordem recusada no menu (ex: falta Vínculo pro ataque)

@export_group("Vínculo")
## Vínculo mínimo pra abrir o menu
@export var min_bond_to_open: float = 20.0
## Gasto por segundo (real) só de ficar no menu
@export var idle_drain: float = 6.0
## Gasto extra por segundo (real) enquanto o lobo anda
@export var move_drain: float = 14.0
## Multiplica o gasto de andar quando o lobo corre (sprint)
@export var run_drain_mult: float = 2.0
@export_group("")

@export_range(0.05, 1.0, 0.05) var slow_time_scale: float = 0.25
@export var camera_follows_wolf := true

const SKILL_ACTIONS: Array[StringName] = [&"skill_1", &"skill_2", &"skill_3"]
# o que o clique pode mirar: hurtbox dos inimigos e objetos interativos (alavanca)
const TARGET_MASK := 2048 | 256 # enemy_hurtbox, interactable
const TARGET_PICK_RADIUS := 28.0 # tolerância do clique (px do mundo)

var is_open := false

var _player: Character
var _camera: Camera2D
var _camera_rest_position := Vector2.ZERO
var _camera_smoothing_speed := 0.0

@onready var wolf: Companion = get_parent()

func _ready() -> void:
	# o _ready do filho roda antes do pai: os @onready do lobo (health) ainda não existem
	wolf.ready.connect(func(): wolf.health.died.connect(close), CONNECT_ONE_SHOT)

func _exit_tree() -> void:
	close() # nunca deixa o jogo em câmera lenta

# _unhandled_input: pause e inventário pausam a árvore e já recebem o input antes.
# Os botões da HUD do menu consomem o clique antes de chegar aqui
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("wolf_menu"):
		get_viewport().set_input_as_handled()
		if is_open:
			close()
		else:
			open()
	elif event.is_action_pressed("wolf_recall"):
		get_viewport().set_input_as_handled()
		recall()
	elif is_open and event.is_action_pressed("fire"):
		get_viewport().set_input_as_handled()
		attack_at(wolf.get_global_mouse_position())
	elif is_open:
		for i in SKILL_ACTIONS.size():
			if event.is_action_pressed(SKILL_ACTIONS[i]):
				get_viewport().set_input_as_handled()
				use_skill(i)
				return

func _process(delta: float) -> void:
	if not is_open:
		return
	var real_delta := delta / Engine.time_scale
	var rate := idle_drain
	if wolf.is_moving():
		rate += move_drain * (run_drain_mult if wolf.is_running else 1.0)
	if not wolf.stamina.drain(rate, real_delta):
		close() # acabou o Vínculo
		return
	if _camera != null and is_instance_valid(_player):
		_camera.position = _camera_rest_position + _player.to_local(wolf.global_position)

# ==============================================================================
# API (a HUD do menu chama estas também)
# ==============================================================================
func can_open() -> bool:
	if is_open or wolf.state == Companion.State.DEAD:
		return false
	_player = get_tree().get_first_node_in_group("player") as Character
	if _player == null or _player.health.health <= 0:
		return false
	return wolf.stamina.stamina >= min_bond_to_open

func open() -> void:
	if is_open:
		return
	if not can_open():
		open_failed.emit()
		return
	is_open = true

	Engine.time_scale = slow_time_scale
	_player.call("set_can_move", false)
	wolf.stamina.regen_paused = true # o Vínculo só volta a regenerar depois (é a recarga do menu)
	wolf.start_command()
	_follow_wolf_with_camera()

	if not _player.health.died.is_connected(close):
		_player.health.died.connect(close)
	opened.emit()
	Events.wolf_menu_opened.emit()

func close() -> void:
	if not is_open:
		return
	is_open = false

	Engine.time_scale = 1.0
	if is_instance_valid(_player):
		_player.call("set_can_move", true)
	wolf.stamina.regen_paused = false
	wolf.end_command()
	_restore_camera()

	# recarga do menu: até ter Vínculo pra abrir de novo
	wolf.command_cooldown_started.emit(wolf.stamina.time_until(min_bond_to_open))
	closed.emit()
	Events.wolf_menu_closed.emit()

# C: dentro do menu, encerra e o lobo volta a seguir; fora, só chama de volta
func recall() -> void:
	if is_open:
		close()
	wolf.follow()

# clique no menu: ataca o alvo sob o cursor (ou golpeia na direção do clique)
func attack_at(point: Vector2) -> void:
	if not is_open or wolf.state != Companion.State.COMMANDED:
		return # já está indo atacar / golpeando
	if not wolf.stamina.spend(wolf.attack_cost):
		action_failed.emit("Vínculo insuficiente")
		return
	wolf.order_attack(target_at(point), point)

## Inimigo (dono da hurtbox) ou objeto interativo sob o ponto; null se não houver.
## Pública: a HUD contextual usa pra saber o que está sob o cursor
func target_at(point: Vector2) -> Node2D:
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = TARGET_PICK_RADIUS
	query.shape = circle
	query.transform = Transform2D(0.0, point)
	query.collision_mask = TARGET_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var best: Node2D = null
	var best_distance := INF
	for hit in wolf.get_world_2d().direct_space_state.intersect_shape(query, 16):
		var area := hit["collider"] as Area2D
		if area == null:
			continue
		# hurtbox: o alvo é o personagem dono; alavanca/interativo: a própria área
		var target: Node2D = area.get_parent() if area is Hurtbox else area
		if not target.has_method("take_damage") and not area.has_method("take_damage"):
			continue
		var distance := point.distance_squared_to(target.global_position)
		if distance < best_distance:
			best_distance = distance
			best = target
	return best

func use_skill(index: int) -> void:
	if is_open:
		wolf.use_skill(index)

# ==============================================================================
# CÂMERA
# ==============================================================================
# a câmera é filha do jogador: desloca ela até o lobo e devolve ao fechar
func _follow_wolf_with_camera() -> void:
	_camera = null
	if not camera_follows_wolf:
		return
	_camera = _player.get_node_or_null("Camera2D") as Camera2D
	if _camera == null:
		return
	_camera_rest_position = _camera.position
	_camera_smoothing_speed = _camera.position_smoothing_speed
	_camera.position_smoothing_speed = _camera_smoothing_speed / slow_time_scale # suavização em tempo real

func _restore_camera() -> void:
	if _camera == null or not is_instance_valid(_camera):
		_camera = null
		return
	_camera.position = _camera_rest_position
	_camera.position_smoothing_speed = _camera_smoothing_speed
	_camera = null
