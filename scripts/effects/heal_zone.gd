extends Area2D
class_name HealZone

# Campo de cura do Sacerdote (TDD 09): círculo fixo no chão que cura os inimigos dentro dele
# a cada tick, por um tempo. Fica no nó "projectiles" (sem a escala da chunk; a troca de
# chunk limpa). O Atrair do lobo tira os inimigos de dentro (GDD).
# Visual procedural: troque o _draw por um sprite quando houver arte.

const ENEMY_BODY_LAYER := 32 # camada "enemy" (corpos)

var radius := 180.0
var heal_per_tick := 8
var tick := 0.5
var duration := 5.0
var color := Color(0.45, 1.0, 0.55)

var _tick_timer := 0.0
var _life := 0.0

## Cria um campo em pos
static func spawn(context: Node, pos: Vector2, zone_radius: float, heal: int, tick_time: float, \
		zone_duration: float) -> HealZone:
	var zone := HealZone.new()
	zone.radius = zone_radius
	zone.heal_per_tick = heal
	zone.tick = tick_time
	zone.duration = zone_duration
	var parent := context.get_tree().get_first_node_in_group("projectiles")
	if parent == null:
		parent = context.get_tree().current_scene
	parent.add_child(zone)
	zone.global_position = pos
	return zone

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	collision_layer = 0
	collision_mask = ENEMY_BODY_LAYER
	monitorable = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	add_child(shape)
	z_index = -1 # no chão, embaixo dos personagens
	_tick_timer = tick
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)

func _physics_process(delta: float) -> void:
	_life += delta
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer += tick
		_heal_inside()
	if _life >= duration:
		set_physics_process(false)
		var tween := create_tween()
		tween.tween_property(self, "modulate:a", 0.0, 0.3)
		tween.tween_callback(queue_free)
	queue_redraw()

func _heal_inside() -> void:
	for body in get_overlapping_bodies():
		var enemy := body as Enemy
		if enemy == null or enemy.state == Enemy.State.DEAD or enemy.health.health <= 0:
			continue
		if enemy.health.health < enemy.health.max_health:
			enemy.health.heal(heal_per_tick)
			SkillFX.burst(get_parent(), enemy.global_position, color, 6, 70.0)

func is_inside(enemy: Node2D) -> bool:
	return overlaps_body(enemy)

func _draw() -> void:
	var pulse := 1.0 + sin(_life * 6.0) * 0.02
	draw_circle(Vector2.ZERO, radius * pulse, Color(color, 0.14))
	draw_arc(Vector2.ZERO, radius * pulse, 0.0, TAU, 64, Color(color, 0.7), 4.0, true)
