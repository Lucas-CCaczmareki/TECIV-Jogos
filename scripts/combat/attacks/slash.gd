extends AtkScene
class_name Slash

# Setar frames específicos de dano evita q a gente sofra dano
# logo na instanciação do ataque, onde a animação ainda não apareceu na tela
# dando um efeito indesejado
@export var first_hit_frame: int = 2 # primeiro frame que causa dano
@export var last_hit_frame: int = 3 # último frame que causa dano

@export_group("Hitbox em leque")
## Animações com hitbox em triângulo (o sprite é um leque, não uma meia-lua). As outras
## continuam com o retângulo da cena
@export var triangle_animations: Array[StringName] = [&"slash_3"]
## Triângulo em px do sprite (antes da escala da cena): ponta do lado de quem golpeia (-x),
## base na frente. Medido nos quadros de dano do sword_slash_combo3
@export var triangle_points: PackedVector2Array = PackedVector2Array([Vector2(-8, 0.5), Vector2(16, -12.4), Vector2(16, 13.4)])
@export_group("")

var _hitbox_mult := 1.0
var _shape_for := &"" # animação pra qual a hitbox já foi montada

@onready var animation: AnimatedSprite2D = $Area2D/AnimatedSprite2D

# monitoring tem q começar desativado no inspector
# pra area 2d n causar dano imediatamente
func _ready() -> void:
	super()
	animation.frame_changed.connect(_update_hitbox)
	animation.animation_changed.connect(_fit_shape_to_animation)
	animation.animation_finished.connect(_on_animation_finished)
	_update_hitbox()

func set_hitbox_size_multiplier(mult: float) -> void:
	_hitbox_mult = maxf(mult, 0.01)
	super(mult)

# leque (triângulo) nas animações de triangle_animations; o retângulo da cena nas outras.
# A arma escolhe a animação depois de pôr o golpe na árvore, então isso roda no 1º frame dela
func _fit_shape_to_animation() -> void:
	if animation.animation == _shape_for:
		return
	_shape_for = animation.animation
	if not _shape_for in triangle_animations or triangle_points.size() < 3:
		return
	var shape := ConvexPolygonShape2D.new()
	var points := PackedVector2Array()
	for p in triangle_points:
		points.append(p * _hitbox_mult)
	shape.points = points
	col_shape.shape = shape
	col_shape.position = Vector2.ZERO
	col_shape.scale = animation.scale # mesma escala do sprite (o retângulo tinha a dele)

# Ativa a área de dano apenas nos frames de impacto
func _update_hitbox() -> void:
	_fit_shape_to_animation()
	# avalia se a animação está nos frames de dano
	var active := (
		animation.is_playing()
		and animation.frame >= first_hit_frame
		and animation.frame <= last_hit_frame
	)
	collision.set_deferred("monitoring", active)

# A AtkScene termina quando sua animação acaba (chamda pelo signal animation_finished)
func _on_animation_finished() -> void:
	collision.set_deferred("monitoring", false)
	queue_free()
