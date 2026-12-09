extends AtkScene
class_name Bullet

# comportamento específico da bullet
# ela se move em direção à onde foi disparada

## Som da bala batendo na parede (corpo sem take_damage). Vazio: sem som
@export var wall_hit_sfx: SoundFx = preload("res://resources/sfx/bullet_wall.tres")
func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	pass

# _hit_targets só barra o MESMO alvo. Com inimigos sobrepostos, os sinais de cada um chegam
# no mesmo frame, antes do queue_free (deferido) valer. A bala não atravessa: para no 1o.
func _process_collision(target: Node2D) -> void:
	if is_queued_for_deletion():
		return
	super(target)

func _on_hit(target: Node2D) -> void:
	if not target.has_method("take_damage"):
		Audio.play_2d(wall_hit_sfx, global_position, Audio.BUS_WEAPONS)
	queue_free()
