extends AtkScene
class_name Bullet

# comportamento específico da bullet
# ela se move em direção à onde foi disparada
func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	pass

# _hit_targets só barra o MESMO alvo. Com inimigos sobrepostos, os sinais de cada um chegam
# no mesmo frame, antes do queue_free (deferido) valer. A bala não atravessa: para no 1o.
func _process_collision(target: Node2D) -> void:
	if is_queued_for_deletion():
		return
	super(target)

func _on_hit(_target: Node2D) -> void:
	queue_free()
