@tool
class_name FlaskIcon
extends Node2D

# Ícone de item: frasco (sprite flask_4 da dungeon) com o líquido pintado na cor do item.
# Usado na HUD, no inventário, na roda de itens e no item caído no chão (no lugar do losango).
# O vidro e o líquido são duas texturas: o líquido é cinza e recebe a cor por modulate.

const GLASS := preload("res://assets/ui/itens/frasco_vidro.png")
const LIQUID := preload("res://assets/ui/itens/frasco_liquido.png")
const SILHOUETTE := preload("res://assets/ui/itens/frasco_silhueta.png") # branca, pro contorno
const SIZE := Vector2(16, 16)

## Cor do líquido (a cor do item)
@export var color := Color.WHITE:
	set(value):
		color = value
		queue_redraw()
## Contorno de 1 px em volta do frasco (alfa 0 = sem contorno)
@export var outline_color := Color(0, 0, 0, 0):
	set(value):
		outline_color = value
		queue_redraw()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	draw_flask(self, Vector2.ZERO, 1.0, color, outline_color)


## Desenha o frasco centrado em `center` num CanvasItem qualquer (ex.: no _draw da roda de itens)
static func draw_flask(canvas: CanvasItem, center: Vector2, scale_by: float, liquid: Color, outline := Color(0, 0, 0, 0)) -> void:
	var size := SIZE * scale_by
	var rect := Rect2(center - size / 2.0, size)
	if outline.a > 0.0:
		for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var moved := Rect2(rect.position + dir * scale_by, size)
			canvas.draw_texture_rect(SILHOUETTE, moved, false, outline)
	canvas.draw_texture_rect(GLASS, rect, false)
	canvas.draw_texture_rect(LIQUID, rect, false, liquid)
