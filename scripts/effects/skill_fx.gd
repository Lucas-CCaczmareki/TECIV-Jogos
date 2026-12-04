extends RefCounted
class_name SkillFX

# Efeitos procedurais das skills do lobo (sem sprites próprios ainda).
# Cada função é um ponto único de troca: quando houver arte, substitua aqui.

const SPECTRAL := Color(0.5, 0.93, 1.0) # mesma cor do Vínculo

## Explosão de partículas espectrais em pos (some sozinha). parent: onde pendurar (ex: o World)
static func burst(parent: Node, pos: Vector2, color := SPECTRAL, amount := 28, speed := 160.0) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.one_shot = true
	particles.amount = amount
	particles.lifetime = 0.55
	particles.explosiveness = 1.0
	particles.direction = Vector2.UP
	particles.spread = 180.0
	particles.gravity = Vector2.ZERO
	particles.initial_velocity_min = speed * 0.4
	particles.initial_velocity_max = speed
	particles.damping_min = speed * 0.8
	particles.damping_max = speed * 1.2
	particles.scale_amount_min = 3.0
	particles.scale_amount_max = 6.0
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	ramp.set_color(1, Color(color, 0.0))
	particles.color_ramp = ramp
	particles.z_index = 20
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles

## Pisca o item numa cor e volta (tempo real: aparece igual na câmera lenta do menu)
static func flash(item: CanvasItem, color := SPECTRAL, duration := 0.35) -> void:
	if item == null:
		return
	var base := item.self_modulate
	var tween := item.create_tween().set_ignore_time_scale(true)
	tween.tween_property(item, "self_modulate", color * 1.6, duration * 0.3)
	tween.tween_property(item, "self_modulate", base, duration * 0.7)

## Anel que expande e some em pos (onda do uivo, marcação de alvo)
static func ring(parent: Node, pos: Vector2, radius: float, color := SPECTRAL, duration := 0.5) -> void:
	var line := Line2D.new()
	var points := PackedVector2Array()
	for i in 49:
		points.append(Vector2.RIGHT.rotated(TAU * i / 48.0))
	line.points = points
	line.width = 5.0 / maxf(radius, 1.0) # 5 px no tamanho final
	line.default_color = color
	line.z_index = 20
	line.scale = Vector2.ONE * radius * 0.1
	parent.add_child(line)
	line.global_position = pos
	var tween := line.create_tween().set_parallel()
	tween.tween_property(line, "scale", Vector2.ONE * radius, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(line, "modulate:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(line.queue_free)
