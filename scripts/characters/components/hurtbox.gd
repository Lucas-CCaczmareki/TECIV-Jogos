extends Area2D
class_name Hurtbox

# recebe ataques no lugar do corpo
# não conhece o dono: só avisa por signal (chama pra baixo, avisa pra cima)
signal damaged(amount: float)
signal knockback_requested(impulse: Vector2)
signal stun_requested(duration: float)

func _ready() -> void:
	monitoring = false # só é detectada, não detecta ninguém

# mesmo contrato do TDD 05: o ataque checa has_method("take_damage")
func take_damage(amount: float) -> void:
	damaged.emit(amount)

func apply_knockback(impulse: Vector2) -> void:
	knockback_requested.emit(impulse)
	
# Liga/desliga a detecção por outras áreas (usado nas i-frames do dodge).
# deferido: pode ser chamado de dentro de callback de física, onde mexer em áreas é bloqueado
func set_detectable(value: bool) -> void:
	set_deferred("monitorable", value)

func stun(duration: float) -> void:
	stun_requested.emit(duration)
