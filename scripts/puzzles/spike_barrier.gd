extends Node2D
class_name SpikeBarrier

@export var pressure_plate: PressurePlate
@export var collision_shape: CollisionShape2D
@export var animated_sprite: AnimatedSprite2D
@export var lower_when_plate_pressed := true
@export var disable_collision_for_test := false
@export var raised_animation: StringName = &"raised"
@export var lowered_animation: StringName = &"lowered"

var is_raised := true

func _ready() -> void:
	if collision_shape == null:
		push_error("SpikeBarrier '%s' precisa de collision_shape." % name)
	if animated_sprite == null:
		push_error("SpikeBarrier '%s' precisa de animated_sprite." % name)

	if pressure_plate == null:
		push_error("SpikeBarrier '%s' precisa de pressure_plate." % name)
		_set_raised(true)
		return

	pressure_plate.toggled.connect(_on_pressure_plate_toggled)
	_on_pressure_plate_toggled(pressure_plate.is_active())

func _on_pressure_plate_toggled(is_pressed: bool) -> void:
	_set_raised(not is_pressed if lower_when_plate_pressed else is_pressed)

func _set_raised(value: bool) -> void:
	is_raised = value
	if collision_shape != null:
		collision_shape.set_deferred("disabled", not is_raised or disable_collision_for_test)

	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return
	var animation := raised_animation if is_raised else lowered_animation
	if animated_sprite.sprite_frames.has_animation(animation):
		animated_sprite.play(animation)
