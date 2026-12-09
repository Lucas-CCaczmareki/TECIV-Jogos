extends Node2D
class_name ShieldArc

# Arco do escudo frontal do Tank (procedural, sem sprite ainda). O dono posiciona e gira
# (global) todo frame; pisca quando bloqueia. Quando houver arte, trocar aqui.

@export var radius: float = 95.0 # px do mundo
@export var arc_deg: float = 180.0
@export var width: float = 7.0
@export var color: Color = Color(0.55, 0.85, 1.0, 0.55)
@export var flash_color: Color = Color(1.0, 0.95, 0.6, 1.0)

var _flash := 0.0

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	top_level = true # ignora a escala do dono (a chunk tem escala 5)
	z_index = 5

func flash() -> void:
	_flash = 1.0

func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 4.0, 0.0)
	queue_redraw()

func _draw() -> void:
	var half := deg_to_rad(arc_deg) * 0.5
	var c := color.lerp(flash_color, _flash)
	draw_arc(Vector2.ZERO, radius, -half, half, 32, c, width + _flash * 4.0, true)
