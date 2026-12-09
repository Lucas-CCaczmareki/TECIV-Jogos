extends Node2D
class_name DangerCircle

# Círculo de perigo no chão (Chuva de Escombros do boss): enche durante o aviso e quem criou
# explode no fim. Cada círculo avisa a IA do lobo com o próprio id (ela guarda um aviso por id,
# então vários círculos juntos não se sobrescrevem) e encerra o aviso ao sair da árvore.

var radius := 130.0
var duration := 1.0
var color := Color(1.0, 0.35, 0.25)
var _time := 0.0

## Cria em pos, num nó de escala 1 (o "projectiles" do World)
static func spawn(parent: Node, pos: Vector2, circle_radius: float, time: float, \
		tint := Color(1.0, 0.35, 0.25)) -> DangerCircle:
	var circle := DangerCircle.new()
	circle.radius = circle_radius
	circle.duration = time
	circle.color = tint
	parent.add_child(circle)
	circle.global_position = pos
	Events.enemy_attack_telegraphed.emit(circle.get_instance_id(), pos, pos, circle_radius, time)
	return circle

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	z_index = -1 # no chão, por baixo dos personagens

func _process(delta: float) -> void:
	_time = minf(_time + delta, duration)
	queue_redraw()

func _draw() -> void:
	var k := _time / duration if duration > 0.0 else 1.0
	draw_circle(Vector2.ZERO, radius, Color(color, 0.22))
	draw_circle(Vector2.ZERO, radius * k, Color(color, 0.42))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(0, 0, 0, 0.6), 9.0) # contorno escuro: destaca no chão
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color, 1.0), 5.0)

func _exit_tree() -> void:
	Events.enemy_attack_ended.emit(get_instance_id())
