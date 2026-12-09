extends Node2D
class_name AtkScene

# TODO: Preciso implementar lifetime das bullets
@export var speed: float = 500.0
@export var max_range: float = 1200
@export var lifetime: float = 2.0
var damage: float
var knockback_force: float
var stun_duration: float = 0.0

@onready var direction: Vector2 = transform.x # me retorna um vetor normalizado na mesma direção do eixo x da bullet em relação ao mundo
@onready var collision: Area2D = $Area2D
@onready var sprite: Sprite2D = get_node_or_null("Area2D/Sprite2D") as Sprite2D
@onready var col_shape: CollisionShape2D = $Area2D/CollisionShape2D

var _hit_targets: Array[Node2D] = []
var target_mask: int = 0
var aim_point: Vector2 = Vector2.ZERO
var source_group: StringName = &"" # grupo de quem atacou ("player" / "companion"), pro aggro

#signal hit()

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	if target_mask != 0:
		collision.collision_mask = target_mask
	
	# connect this signal with the function
	collision.body_entered.connect(_process_collision)
	collision.area_entered.connect(_on_area_entered)
	
	# cria um tween pra dar queue_free na attackscene com base no lifetime
	var tween_lifetime = create_tween()
	tween_lifetime.tween_interval(lifetime)
	pass
	tween_lifetime.tween_callback(queue_free)

# O próprio node Area2D da bullet scene dispara o sinal e envia como parãmetro 
# o nodo que entrou na área de colisão da bullet

# it's necessary to receive the node as a parameter because is sent by the signal
# if not received, it will launch an error. It sends the body/area you collided
func _process_collision(target: Node2D) -> void:
	if target.is_in_group("low_obstacle"): # obstáculo baixo: o ataque passa por cima
		return

	# Cada alvo só pode ser atingido uma vez pela mesma AtkScene
	if target in _hit_targets:
		return
	_hit_targets.append(target)
	
	#hit.emit()
	_apply_effects(target)
	_on_hit(target)
	pass

func _apply_effects(target: Node2D) -> void:
	# Hurtbox recebe a direção do golpe (escudo do Tank); bloqueado = sem empurrão nem stun
	if target is Hurtbox:
		if not (target as Hurtbox).receive_hit(damage, _hit_direction(target), source_group):
			return
	elif target.has_method("take_damage"):
		target.take_damage(damage)
		
	if target.has_method("apply_knockback"):
		# simplesmente multiplica a direção (1,0) pela força (200) -> (200,0)
		target.apply_knockback(_hit_direction(target) * knockback_force)
		
	# Só aplica stun em alvos atingidos que suportam esse efeito
	if stun_duration > 0.0 and target.has_method("take_damage") and target.has_method("stun"):
		target.stun(stun_duration)

# para onde o golpe vai ao atingir target (dano com direção e empurrão). Padrão: a direção
# do ataque. A Explosion sobrescreve (do centro pra fora)
func _hit_direction(_target: Node2D) -> Vector2:
	return direction

# hurtboxes são Area2D. Outras áreas (baú, alavanca, pickup) não têm take_damage
# e são ignoradas, senão a bala sumiria em cima delas
func _on_area_entered(area: Area2D) -> void:
	if area.has_method("take_damage"):
		_process_collision(area)

func _on_hit(_target: Node2D) -> void:
	pass

func set_damage(dmg: float) -> void:
	damage = dmg

func set_stun_duration(duration: float) -> void:
	stun_duration = maxf(duration, 0.0)

func set_target_mask(mask: int) -> void:
	target_mask = mask
	
func set_knockback_force(force: float) -> void:
	knockback_force = force
	
func set_aim_point(point: Vector2) -> void:
	aim_point = point	

func set_hitbox_size_multiplier(mult: float) -> void:
	var hit_shape := get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D

	if hit_shape == null or hit_shape.shape == null:
		return

	if hit_shape.shape is RectangleShape2D:
		# Duplica o Resource para não alterar outras instâncias
		var shape := hit_shape.shape.duplicate() as RectangleShape2D

		# Aumenta ou diminui a área de colisão
		shape.size *= maxf(mult, 0.01)
		hit_shape.shape = shape
