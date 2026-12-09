extends Node2D
class_name BossCrystal

# Cristal de Ancoragem (GDD 05, fase 3 do boss): enquanto houver um de pé, a defesa do Rei fica
# alta; cada um destruído abre uma janela de dano (quem conta é o Boss). Nascem em pontos
# escondidos da arena (Marker2D no grupo "boss_crystal_point", movíveis no editor).
# Tem Hurtbox na camada de inimigo (2048): tiros e a mordida do lobo acertam. Não bloqueia
# passagem. Visual procedural (sem arte ainda): troque em _draw().

signal destroyed

var health := 120
var size := 34.0 # meia altura do losango (px do mundo)
var color := Color(0.6, 0.85, 1.0)
var _flash := 0.0
var _time := 0.0
var _done := false

static func spawn(parent: Node, pos: Vector2, crystal_health: int) -> BossCrystal:
	var crystal := BossCrystal.new()
	crystal.health = crystal_health
	parent.add_child(crystal)
	crystal.global_position = pos
	return crystal

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	var hurtbox := Hurtbox.new()
	hurtbox.collision_layer = 2048
	hurtbox.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(size * 1.4, size * 2.2)
	var node := CollisionShape2D.new()
	node.shape = shape
	node.position = Vector2(0, -size)
	hurtbox.add_child(node)
	add_child(hurtbox)
	hurtbox.damaged.connect(_on_damaged)
	SkillFX.burst(get_parent(), global_position + Vector2(0, -size), color, 20, 220.0)

func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(_flash - delta * 5.0, 0.0)
	queue_redraw()

func _on_damaged(amount: float) -> void:
	if _done:
		return
	health -= roundi(amount)
	_flash = 1.0
	if health <= 0:
		_done = true
		SkillFX.burst(get_parent(), global_position + Vector2(0, -size), color, 36, 360.0)
		destroyed.emit()
		queue_free()

func _draw() -> void:
	var bob := sin(_time * 3.0) * 4.0
	var center := Vector2(0, -size * 1.2 + bob)
	var points := PackedVector2Array([
		center + Vector2(0, -size), center + Vector2(size * 0.6, 0),
		center + Vector2(0, size), center + Vector2(-size * 0.6, 0)])
	draw_circle(Vector2.ZERO, size * 0.7, Color(0, 0, 0, 0.25)) # sombra no chão
	draw_circle(center, size * 1.3, Color(color, 0.15 + 0.1 * sin(_time * 4.0)))
	draw_colored_polygon(points, color.lerp(Color.WHITE, _flash * 0.8))
	draw_polyline(points + PackedVector2Array([points[0]]), Color(1, 1, 1, 0.8), 2.0)
