@tool
extends DirectionalLight2D
class_name GameDirectionalLight

# Luz direcional (sol, luar, claridade de uma área aberta). No 2D ela cobre a tela INTEIRA,
# não tem posição nem alcance: serve pra mudar a luz geral de uma chunk ou, com sombras
# ligadas, pra paredes projetarem sombra numa direção (a rotação do nó). Em modo Subtrair
# escurece em vez de clarear. Pra luz de um lugar só, use GamePointLight/GameSpotLight.

enum Mode { ADD, SUBTRACT, MIX }

## Cor da luz
@export var light_color := Color(0.75, 0.85, 1.0):
	set(value):
		light_color = value
		_apply()
## Força da luz
@export_range(0.0, 4.0, 0.01, "or_greater") var intensity := 0.3:
	set(value):
		intensity = value
		_apply()
## Somar clareia, Subtrair escurece, Misturar troca a cor do que ilumina
@export var mode := Mode.ADD:
	set(value):
		mode = value
		_apply()
## Ilumina também os personagens (camada de luz 2)
@export var affects_characters := true:
	set(value):
		affects_characters = value
		_apply()
## Paredes projetam sombra na direção da luz (precisa dos oclusores das paredes)
@export var cast_shadows := false:
	set(value):
		cast_shadows = value
		_apply()
## Comprimento máximo das sombras (px)
@export_range(0.0, 10000.0, 1.0, "or_greater", "suffix:px") var shadow_length := 600.0:
	set(value):
		shadow_length = value
		_apply()

func _ready() -> void:
	_apply()

func _apply() -> void:
	color = light_color
	energy = intensity
	blend_mode = [Light2D.BLEND_MODE_ADD, Light2D.BLEND_MODE_SUB, Light2D.BLEND_MODE_MIX][mode]
	range_item_cull_mask = 3 if affects_characters else 1
	shadow_enabled = cast_shadows
	shadow_item_cull_mask = 1
	shadow_filter = Light2D.SHADOW_FILTER_PCF5
	max_distance = shadow_length
