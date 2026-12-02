extends Enemy

@export var attack_range: float = 100.0

@onready var weapon_manager: WeaponManager = $WeaponManager

func _ready() -> void:
	super()
	var weapon := weapon_manager.get_weapon()
	weapon.attack_started.connect(_on_attack_started)
	weapon.attack_finished.connect(_on_attack_finished)

func _update_movement(delta: float) -> void:
	super(delta)
	if state == State.CHASE and is_instance_valid(target) and not _has_clear_line_of_sight(target):
		state = State.IDLE
		move_velocity = Vector2.ZERO
		_has_path_target = false
		return

	if not is_instance_valid(target):
		return

	weapon_manager.aim_at(target.global_position)

	if state == State.CHASE:
		if global_position.distance_to(target.global_position) <= attack_range:
			weapon_manager.get_weapon().try_attack()

func _on_attack_started() -> void:
	if state == State.CHASE:
		state = State.ATTACK

func _on_attack_finished() -> void:
	if state == State.ATTACK:
		state = State.CHASE
