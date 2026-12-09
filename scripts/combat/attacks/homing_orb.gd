extends Node2D
class_name HomingOrb

# Orbe Perseguidor do boss (GDD 05): segue o alvo devagar, com curva limitada, por alguns
# segundos e explode ao tocar no alvo (o jogador, ou o lobo depois do Atrair) ou numa parede.
# Ao fim do tempo só se desfaz.
# - Pode ser destruído: tem uma Hurtbox na camada de inimigo (2048), então tiros e a mordida
#   do lobo acertam.
# - Atrair (skill do lobo) redireciona: está no grupo "tauntable" e passa a seguir o lobo.
# Visual procedural (sem arte ainda): troque em _draw().

const TOUCH_MASK := 1 | 512 | 1024 # parede, hurtbox do jogador e do lobo
const HIT_MASK := 512 | 1024

var speed := 180.0
## Quanto a direção pode girar por segundo (radianos): baixo = curva aberta, dá pra driblar
var turn_rate := 2.2
var lifetime := 5.0
var damage := 30.0
var knockback := 350.0
var explosion_radius := 110.0
var health := 30
var radius := 24.0
var color := Color(0.72, 0.45, 1.0)
var target: Node2D
var direction := Vector2.RIGHT

var _age := 0.0
var _taunt_timer := 0.0
var _done := false

## Cria em pos (nó de escala 1, o "projectiles" do World), saindo na direção dir
static func spawn(parent: Node, pos: Vector2, dir: Vector2, follow: Node2D, orb_speed: float) -> HomingOrb:
	var orb := HomingOrb.new()
	orb.direction = dir.normalized() if dir != Vector2.ZERO else Vector2.DOWN
	orb.target = follow
	orb.speed = orb_speed
	parent.add_child(orb)
	orb.global_position = pos
	return orb

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	add_to_group("tauntable")
	z_index = 10

	var touch := Area2D.new()
	touch.collision_layer = 0
	touch.collision_mask = TOUCH_MASK
	touch.monitorable = false
	touch.add_child(_circle_shape(radius * 0.7))
	add_child(touch)
	touch.body_entered.connect(_on_body_entered)
	touch.area_entered.connect(_on_area_entered)

	var hurtbox := Hurtbox.new()
	hurtbox.collision_layer = 2048
	hurtbox.collision_mask = 0
	hurtbox.add_child(_circle_shape(radius))
	add_child(hurtbox)
	hurtbox.damaged.connect(_on_damaged)

func _circle_shape(r: float) -> CollisionShape2D:
	var shape := CircleShape2D.new()
	shape.radius = r
	var node := CollisionShape2D.new()
	node.shape = shape
	return node

## Atrair do lobo: segue quem atraiu por um tempo
func taunt(source: Node2D, duration: float) -> void:
	if _done or not is_instance_valid(source):
		return
	target = source
	_taunt_timer = duration
	SkillFX.burst(get_parent(), global_position, SkillFX.SPECTRAL, 10, 120.0)

func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _taunt_timer > 0.0:
		_taunt_timer -= delta
		if _taunt_timer <= 0.0:
			target = null # acabou o Atrair: volta pro jogador
	if not is_instance_valid(target):
		target = get_tree().get_first_node_in_group("player") as Node2D
	if target:
		var desired := global_position.direction_to(target.global_position)
		var turn := clampf(direction.angle_to(desired), -turn_rate * delta, turn_rate * delta)
		direction = direction.rotated(turn)
	global_position += direction * speed * delta
	if _age >= lifetime:
		_fade_out()
	queue_redraw()

func _draw() -> void:
	var pulse := 1.0 + 0.12 * sin(_age * 10.0)
	var alpha := 1.0
	if lifetime - _age < 0.8: # piscando: está para sumir
		alpha = 0.45 + 0.55 * absf(sin(_age * 18.0))
	draw_circle(Vector2.ZERO, radius * 1.6 * pulse, Color(color, 0.22 * alpha))
	draw_circle(Vector2.ZERO, radius * pulse, Color(color, 0.85 * alpha))
	draw_circle(Vector2.ZERO, radius * 0.45, Color(1.0, 0.9, 1.0, 0.95 * alpha))

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("low_obstacle"): # espinhos baixos: passa por cima
		return
	_explode()

# só explode no alvo que persegue (o jogador, ou o lobo depois do Atrair): o lobo colado no boss
# não "engole" os orbes. A explosão pega quem estiver perto
func _on_area_entered(area: Area2D) -> void:
	if area is Hurtbox and is_instance_valid(target) and area.get_parent() == target:
		_explode()

# os sinais chegam durante a física: a explosão (Area2D nova) entra depois
func _explode() -> void:
	if _done:
		return
	_done = true
	_spawn_explosion.call_deferred()

func _spawn_explosion() -> void:
	Explosion.spawn(self, global_position, explosion_radius, damage, knockback, HIT_MASK)
	queue_free()

func _on_damaged(amount: float) -> void:
	if _done:
		return
	health -= roundi(amount)
	if health <= 0:
		_done = true
		SkillFX.burst(get_parent(), global_position, color, 20, 260.0)
		queue_free()

func _fade_out() -> void:
	_done = true
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(queue_free)
