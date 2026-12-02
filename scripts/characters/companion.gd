extends Character

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var follow_distance: float = 120.0
@export_range(0.5, 3.0, 0.1) var teleport_distance_screens: float = 0.5

const COMMAND_STAY_DURATION: float = 2.0
const COMMAND_ARRIVAL_DISTANCE: float = 8.0

# estados do TDD (08). Por enquanto só FOLLOW, HOLD e DEAD têm comportamento:
# ATTACK entra no L8 (golpe com Hitbox) e COMMANDED no L9 (menu do lobo).
enum State { FOLLOW, COMMANDED, ATTACK, HOLD, DEAD }
@export var state: State = State.FOLLOW # permite deixar o companion parado (HOLD) pelo Inspector pra testar
var waiting_for_command_target := false
var temporary_command_active := false
var command_target := Vector2.ZERO
var command_stay_timer := 0.0

@export var weapon_pivot: WeaponPivot
@export var weapon_scene: PackedScene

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
	if not Events.room_started.is_connected(_on_room_started):
		Events.room_started.connect(_on_room_started)
	# TODO: não tá funcionando, vou ter que arrumar. Enfim, ver oq tem que fazer agr
	# acho que o principal é começar a focar nos scripts dos personagens ou das atk scenes
	# e fazer as classes separadinhas direito
	
	#var weapon := weapon_scene.instantiate()
	#weapon_pivot.add_child(weapon)
	#weapon_pivot.set_aim(player.global_position)
	#weapon_pivot.set_aim(get_global_mouse_position())
	pass

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("wolf_menu") and not event.is_echo():
		if state == State.DEAD:
			return
		# Temporário: o TDD especifica que Q abre o menu de comandos; este clique-direcionado
		# é apenas um comportamento básico e não representa o comportamento correto/final.
		waiting_for_command_target = true
		temporary_command_active = false
		get_viewport().set_input_as_handled()
		return

	if waiting_for_command_target and event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			waiting_for_command_target = false
			temporary_command_active = true
			command_target = get_global_mouse_position()
			command_stay_timer = COMMAND_STAY_DURATION
			get_viewport().set_input_as_handled()

# ==============================================================================
# MOVIMENTO
# ==============================================================================
# TODO: collision shape should change depending on which animation the companion is having
# TODO: o weapon pivot também vai ter que mudar dependendo de pra que lado o companion tá
func _update_movement(_delta: float) -> void:
	if is_stunned():
		move_velocity = Vector2.ZERO
		sprite.pause()
		return

	if temporary_command_active:
		_move_to_command_target(_delta)
	else:
		match state:
			State.FOLLOW:
				_follow_player()
			_: # outros estados
				# HOLD, ATTACK, COMMANDED e DEAD: parado por enquanto
				move_velocity = Vector2.ZERO
	
	# morto não atualiza animação (o sprite fica parado, ver _on_died)
	if state != State.DEAD:
		sprite.update_facing(move_velocity)
		sprite.play_move(move_velocity != Vector2.ZERO)

func _move_to_command_target(delta: float) -> void:
	if global_position.distance_to(command_target) > COMMAND_ARRIVAL_DISTANCE:
		move_velocity = global_position.direction_to(command_target) * get_speed()
		return

	move_velocity = Vector2.ZERO
	command_stay_timer -= delta
	if command_stay_timer <= 0.0:
		temporary_command_active = false

func _follow_player() -> void:
	if player == null:
		move_velocity = Vector2.ZERO
		return
	
	# this is the same as 
	# dá um Vector2 apontando pra direção do player
	var distance: float = global_position.distance_to(player.global_position)
	
	if distance > _teleport_distance():
		summon_to_player()
		return

	if distance > follow_distance:
		# var direction = (player.global_position - global_position).normalized()
		var direction: Vector2 = global_position.direction_to(player.global_position)
		move_velocity = direction * get_speed()
	else:
		move_velocity = Vector2.ZERO # para de se mover

func _teleport_distance() -> float:
	var screen_size := get_viewport_rect().size
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera != null and camera.zoom.x > 0.0 and camera.zoom.y > 0.0:
		screen_size /= camera.zoom
	return screen_size.length() * teleport_distance_screens

func summon_to_player() -> void:
	if not is_instance_valid(player) or state == State.DEAD:
		return

	var direction := player.velocity.normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	global_position = player.global_position + direction * minf(follow_distance * 0.5, 64.0)
	move_velocity = Vector2.ZERO

func _on_room_started(_room_id: StringName) -> void:
	summon_to_player()

# ==============================================================================
# MORTE
# ==============================================================================
func _on_died() -> void:
	state = State.DEAD
	waiting_for_command_target = false
	temporary_command_active = false
	move_velocity = Vector2.ZERO
	sprite.pause()
