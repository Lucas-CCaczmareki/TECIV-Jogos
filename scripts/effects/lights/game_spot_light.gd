@tool
extends GamePointLight
class_name GameSpotLight

# Holofote: um cone de luz saindo do nó. A direção é a rotação do nó (0° = pra direita;
# gira no editor como qualquer Node2D). O raio da GamePointLight vira o alcance do cone.
# No editor aparece uma seta e as bordas do cone (não aparecem no jogo).

## Abertura do cone (graus)
@export_range(5.0, 360.0, 1.0, "suffix:°") var angle := 45.0:
	set(value):
		angle = value
		_apply()
## Suavidade das bordas laterais do cone (0 = corte seco)
@export_range(0.0, 1.0, 0.01) var edge_softness := 0.5:
	set(value):
		edge_softness = value
		_apply()

func _texture_size() -> int:
	return TEX_SIZE * 2

func _texture_key() -> String:
	return "spot_%.2f_%.0f_%.2f" % [softness, angle, edge_softness]

# o vértice do cone fica no centro da textura (a outra metade fica preta): assim a luz
# gira em volta do próprio nó e o alcance usa a mesma conta do raio
func _texel(v: Vector2) -> float:
	var half := deg_to_rad(angle) * 0.5
	var a := absf(v.angle())
	var side := 1.0 - smoothstep(half * (1.0 - edge_softness), half + 0.0001, a)
	return _radial(v.length()) * side

func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var reach := radius / _world_scale()
	var half := deg_to_rad(angle) * 0.5
	var c := Color(light_color, 0.8)
	draw_line(Vector2.ZERO, Vector2(reach, 0), c, -1.0)
	draw_line(Vector2(reach, 0), Vector2(reach, 0) + Vector2(-reach * 0.08, reach * 0.05), c, -1.0)
	draw_line(Vector2(reach, 0), Vector2(reach, 0) + Vector2(-reach * 0.08, -reach * 0.05), c, -1.0)
	draw_dashed_line(Vector2.ZERO, Vector2.from_angle(half) * reach, Color(c, 0.4), -1.0, 4.0)
	draw_dashed_line(Vector2.ZERO, Vector2.from_angle(-half) * reach, Color(c, 0.4), -1.0, 4.0)
