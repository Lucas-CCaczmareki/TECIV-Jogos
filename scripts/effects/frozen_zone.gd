extends Node2D
class_name FrozenZone

# Mancha da Zona Congelada (GDD 05, especial da fase 2 do boss): tempo parado no chão.
# - Quem pisa (jogador, lobo) fica lento.
# - Balas do jogador que entram param e ficam presas; quando a mancha acaba, voltam como balas
#   do boss, no sentido contrário.
# - A mordida do lobo (Hitbox dele ligada dentro da mancha) dissipa a mancha, ao custo de
#   Vínculo; as balas presas somem.
# Nasce inativa por appear_time (aviso) e só depois prende e deixa lento.

const BODY_MASK := 2 | 8 # corpos do jogador e do lobo
const BULLET_LAYER_MASK := 1 # as balas (Bullet.tscn) ficam na camada 1
const ENEMY_HURTBOX := 2048 # bala do jogador: a máscara dela mira inimigos

var radius := 150.0
var lifetime := 6.0
var appear_time := 0.6
var slow_mult := 0.5
## Vínculo gasto pelo lobo ao dissipar
var dissipate_cost := 15.0
var color := Color(0.55, 0.85, 1.0)
## Balas devolvidas
var return_speed := 380.0
var return_damage_cap := 25.0
## Quem cria passa a função que dispara as balas devolvidas: func(origin, angle, damage)
var fire_back: Callable

var _age := 0.0
var _active := false
var _done := false
var _caught: Array = [] # [posição, ângulo de volta, dano]
var _area: Area2D

static func spawn(parent: Node, pos: Vector2) -> FrozenZone:
	var zone := FrozenZone.new()
	parent.add_child(zone)
	zone.global_position = pos
	return zone

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	z_index = -1
	_area = Area2D.new()
	_area.collision_layer = 0
	_area.collision_mask = BODY_MASK | BULLET_LAYER_MASK
	_area.monitorable = false
	var shape := CircleShape2D.new()
	shape.radius = radius
	var node := CollisionShape2D.new()
	node.shape = shape
	_area.add_child(node)
	add_child(_area)
	_area.area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if not _active and _age >= appear_time:
		_active = true
		for area in _area.get_overlapping_areas(): # o que já estava dentro ao ativar
			_on_area_entered(area)
	if _active:
		for body in _area.get_overlapping_bodies():
			if body is Character and (body.is_in_group("player") or body.is_in_group("companion")):
				(body as Character).apply_slow(slow_mult, 0.15)
		_check_wolf_bite()
	if _age >= lifetime:
		_finish(true)
	queue_redraw()

func _on_area_entered(area: Area2D) -> void:
	if not _active or _done:
		return
	var bullet := area.get_parent() as AtkScene
	if bullet is Bullet and not bullet.is_queued_for_deletion() and (area.collision_mask & ENEMY_HURTBOX) != 0:
		_caught.append([bullet.global_position, bullet.direction.angle() + PI, minf(bullet.damage, return_damage_cap)])
		bullet.queue_free()

# a Hitbox da mordida não é detectável (monitorable = false): confere pela distância enquanto
# ela está ligada (monitoring = durante o golpe)
func _check_wolf_bite() -> void:
	var wolf := get_tree().get_first_node_in_group("companion") as Node2D
	if wolf == null:
		return
	var bite := wolf.get_node_or_null("Hitbox") as Area2D
	if bite and bite.monitoring and bite.global_position.distance_to(global_position) <= radius:
		_dissipate(wolf)

func _dissipate(wolf: Node) -> void:
	var stamina := wolf.get_node_or_null("StaminaComponent") as StaminaComponent
	if stamina:
		stamina.spend(dissipate_cost)
	SkillFX.burst(get_parent(), global_position, SkillFX.SPECTRAL, 24, radius * 2.0)
	_caught.clear()
	_finish(false)

func _finish(release: bool) -> void:
	if _done:
		return
	_done = true
	if release and fire_back.is_valid():
		for entry in _caught:
			fire_back.call(entry[0], entry[1], entry[2])
	_caught.clear()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(queue_free)

func _draw() -> void:
	var k := clampf(_age / appear_time, 0.0, 1.0) if appear_time > 0.0 else 1.0
	var fill := 0.32 if _active else 0.12
	draw_circle(Vector2.ZERO, radius * k, Color(color, fill))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color, 0.85 if _active else 0.4), 4.0)
	# ponteiros parados: o tempo está congelado aqui
	draw_line(Vector2.ZERO, Vector2(0, -radius * 0.6), Color(color, 0.7), 4.0)
	draw_line(Vector2.ZERO, Vector2(radius * 0.4, 0), Color(color, 0.7), 4.0)
	for entry in _caught: # balas presas
		draw_circle(to_local(entry[0]), 7.0, Color(1.0, 0.95, 0.7, 0.9))
