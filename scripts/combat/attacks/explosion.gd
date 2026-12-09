extends AtkScene
class_name Explosion

# Explosão (TDD 06): dano em área circular, uma vez por alvo. Não é arma equipável: quem cria
# (Bomber, objetos) define raio, dano, empurrão e quem é atingido (máscara).
# O empurrão e a direção do golpe saem do centro pra fora (escudo do Tank conta o lado).
# Visual procedural (SkillFX); quando houver arte, trocar em _play_visual().

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var radius: float = 140.0 # px do mundo
## Por quanto tempo (s) a área causa dano depois de nascer
@export var active_time: float = 0.12
@export var color: Color = Color(1.0, 0.55, 0.2)
## Som da explosão (E13; na cena Explosion.tscn, vale pra todas)
@export var sfx: SoundFx = preload("res://resources/sfx/explosion.tres")
const SCENE_PATH := "res://scenes/combat/attacks/Explosion.tscn"

# ==============================================================================
# API PÚBLICA
# ==============================================================================
## Cria uma explosão em pos (dentro do nó "projectiles", como as balas)
static func spawn(context: Node, pos: Vector2, explosion_radius: float, explosion_damage: float, \
		knockback: float, mask: int) -> Explosion:
	var explosion := (load(SCENE_PATH) as PackedScene).instantiate() as Explosion
	explosion.radius = explosion_radius
	explosion.set_damage(explosion_damage)
	explosion.set_knockback_force(knockback)
	explosion.set_target_mask(mask)
	var parent := context.get_tree().get_first_node_in_group("projectiles")
	if parent == null:
		parent = context.get_tree().current_scene
	parent.add_child(explosion)
	explosion.global_position = pos
	return explosion

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	lifetime = active_time + 0.3 # o visual (partículas) é solto no pai e some sozinho
	super()
	_play_sound.call_deferred() # a posição é definida depois do add_child
	var shape := CircleShape2D.new()
	shape.radius = radius
	col_shape.shape = shape
	var tween := create_tween()
	tween.tween_interval(active_time)
	tween.tween_callback(col_shape.set_deferred.bind("disabled", true))
	_play_visual.call_deferred() # a posição é definida depois do add_child
	# clarão: círculo cheio que some junto da explosão
	z_index = 20
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, lifetime).set_ease(Tween.EASE_IN)

func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, Color(color, 0.45))
	draw_circle(Vector2.ZERO, radius * 0.55, Color(1.0, 0.92, 0.6, 0.6))

# a explosão não se move
func _physics_process(_delta: float) -> void:
	pass

# do centro pra fora
func _hit_direction(target: Node2D) -> Vector2:
	var dir := global_position.direction_to(target.global_position)
	return dir if not dir.is_zero_approx() else Vector2.RIGHT

func _play_visual() -> void:
	var parent := get_parent()
	if parent == null:
		return
	SkillFX.ring(parent, global_position, radius, color, 0.35)
	SkillFX.burst(parent, global_position, color, 40, radius * 2.2)
	SkillFX.burst(parent, global_position, Color(1.0, 0.9, 0.5), 18, radius * 1.2)

func _play_sound() -> void:
	Audio.play_2d(sfx, global_position)
