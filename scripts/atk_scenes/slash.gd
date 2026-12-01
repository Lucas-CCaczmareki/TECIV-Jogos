
extends AtkScene
class_name Slash

# Setar frames específicos de dano evita q a gente sofra dano
# logo na instanciação do ataque, onde a animação ainda não apareceu na tela
# dando um efeito indesejado
@export var first_hit_frame: int = 2 # primeiro frame que causa dano
@export var last_hit_frame: int = 3 # último frame que causa dano

@onready var animation: AnimatedSprite2D = $Area2D/AnimatedSprite2D

# monitoring tem q começar desativado no inspector
# pra area 2d n causar dano imediatamente
func _ready() -> void:
	super()
	animation.frame_changed.connect(_update_hitbox)
	animation.animation_finished.connect(_on_animation_finished)
	_update_hitbox()

# Ativa a área de dano apenas nos frames de impacto
func _update_hitbox() -> void:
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
