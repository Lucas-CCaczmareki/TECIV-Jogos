extends Node2D
class_name SpikeBarrier

@export var pressure_plate: PressurePlate
## Placas extras: os espinhos baixam com qualquer uma pressionada (junto com a de cima)
@export var pressure_plates: Array[PressurePlate] = []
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

	var plates := _plates()
	if plates.is_empty(): # sem placa: começa levantado e quem controla chama set_raised()
		set_raised(true)
		return

	for plate in plates:
		plate.toggled.connect(_on_pressure_plate_toggled.unbind(1))
	_on_pressure_plate_toggled()

func _plates() -> Array[PressurePlate]:
	var plates: Array[PressurePlate] = []
	if pressure_plate != null:
		plates.append(pressure_plate)
	for plate in pressure_plates:
		if plate != null and not plates.has(plate):
			plates.append(plate)
	return plates

# qualquer placa pressionada conta
func _on_pressure_plate_toggled() -> void:
	var is_pressed := false
	for plate in _plates():
		if plate.is_active():
			is_pressed = true
	set_raised(not is_pressed if lower_when_plate_pressed else is_pressed)

func set_raised(value: bool) -> void:
	is_raised = value
	if collision_shape != null:
		collision_shape.set_deferred("disabled", not is_raised or disable_collision_for_test)

	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return
	var animation := raised_animation if is_raised else lowered_animation
	if animated_sprite.sprite_frames.has_animation(animation):
		animated_sprite.play(animation)
