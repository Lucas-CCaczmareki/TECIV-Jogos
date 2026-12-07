extends AtkScene
class_name AreaStrike

# Golpe em área sem visual próprio (TDD 06): uma área circular que fica ativa por um instante
# e acerta cada alvo uma vez, empurrando na direção do golpe. Pra inimigos que batem sem arma
# (o visual é a animação de quem bate, ex: o soco do Tank). Passa pelo contrato normal de dano
# (Hurtbox.receive_hit), então escudo e esfera continuam valendo.

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var radius: float = 60.0 # px do mundo
## Por quanto tempo (s) a área causa dano depois de nascer
@export var active_time: float = 0.1

const SCENE_PATH := "res://scenes/combat/attacks/AreaStrike.tscn"

# ==============================================================================
# API PÚBLICA
# ==============================================================================
## Cria o golpe em pos (dentro do nó "projectiles", como as balas). hit_direction: pra onde
## o golpe empurra (e o lado que o escudo do Tank confere)
static func spawn(context: Node, pos: Vector2, strike_radius: float, strike_damage: float, \
		knockback: float, mask: int, hit_direction: Vector2, stun := 0.0) -> AreaStrike:
	var strike := (load(SCENE_PATH) as PackedScene).instantiate() as AreaStrike
	strike.radius = strike_radius
	strike.set_damage(strike_damage)
	strike.set_knockback_force(knockback)
	strike.set_target_mask(mask)
	strike.stun_duration = stun
	strike.rotation = hit_direction.angle() # o AtkScene lê a direção do eixo x no _ready
	var parent := context.get_tree().get_first_node_in_group("projectiles")
	if parent == null:
		parent = context.get_tree().current_scene
	parent.add_child(strike)
	strike.global_position = pos
	strike.direction = hit_direction.normalized() if not hit_direction.is_zero_approx() else Vector2.RIGHT
	return strike

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	lifetime = active_time + 0.05
	super()
	var shape := CircleShape2D.new()
	shape.radius = radius
	col_shape.shape = shape
	var tween := create_tween()
	tween.tween_interval(active_time)
	tween.tween_callback(col_shape.set_deferred.bind("disabled", true))

# o golpe não se move
func _physics_process(_delta: float) -> void:
	pass
