@tool
extends PointLight2D
class_name GamePointLight

# Luz pontual pra arrastar no mundo (tocha, vela, lanterna, cristal...). Tudo pelo Inspector,
# nos campos daqui: o script escreve sozinho nos campos nativos da Light2D (energy, color,
# texture, texture_scale, shadow_enabled, máscaras), então mexer neles direto não fica.
# O raio é em pixels do mundo: o mesmo preset tem o mesmo tamanho na chunk (escala 5),
# no jogador ou no lobo. Camadas de luz: cenário na 1, personagens na 2
# (Character.CHARACTER_LIGHT_MASK). Anima no editor também.

const TEX_SIZE := 128

## Cor da luz
@export var light_color := Color(1.0, 0.78, 0.5):
	set(value):
		light_color = value
		_apply()
## Força da luz (1 = normal; acima de 1 estoura a cor)
@export_range(0.0, 4.0, 0.01, "or_greater") var intensity := 1.0:
	set(value):
		intensity = value
		_apply()
## Alcance em pixels do mundo (raio)
@export_range(8.0, 2000.0, 1.0, "or_greater", "suffix:px") var radius := 200.0:
	set(value):
		radius = maxf(value, 1.0)
		_apply()
## Suavidade da borda: 1 = vai apagando desde o centro; perto de 0 = círculo de borda dura
@export_range(0.05, 1.0, 0.01) var softness := 0.85:
	set(value):
		softness = value
		_apply()
## Ilumina também os personagens (camada de luz 2). Desligado: só o cenário
@export var affects_characters := true:
	set(value):
		affects_characters = value
		_apply()
## Paredes bloqueiam a luz (precisa dos oclusores das paredes). Custa desempenho:
## deixar desligado em tocha presa na parede (ela nasce dentro do oclusor)
@export var cast_shadows := false:
	set(value):
		cast_shadows = value
		_apply()

@export_group("Tremulação")
## Quanto a força varia (0 = luz fixa; 0.15 = tocha; 0.4 = chama nervosa)
@export_range(0.0, 1.0, 0.01) var flicker_amount := 0.0
## Rapidez da variação (baixo = pulso lento, tipo cristal)
@export_range(0.05, 20.0, 0.05) var flicker_speed := 6.0
## Quanto o raio acompanha a variação
@export_range(0.0, 0.3, 0.01) var flicker_radius := 0.0

static var _textures := {} # cache das texturas geradas (chave = formato), compartilhado
static var _noise: FastNoiseLite
static var _alive := 0 # luzes existentes: a última a sair limpa o cache (senão vaza ao fechar o jogo)

var _time := 0.0
var _phase := 0.0
var _base_scale := 1.0
var _last_world_scale := -1.0

func _init() -> void:
	_alive += 1

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_alive -= 1
		if _alive <= 0:
			_textures.clear()
			_noise = null

func _ready() -> void:
	_phase = randf() * 1000.0 # cada luz tremula do seu jeito
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR # o padrão do projeto é nearest (pixel art)
	_apply()

func _process(delta: float) -> void:
	# a escala do pai pode mudar (editor ou reparent): mantém o raio em pixels do mundo
	if not is_equal_approx(_world_scale(), _last_world_scale):
		_apply()
	if flicker_amount <= 0.0:
		return
	_time += delta
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.05
	var n := _noise.get_noise_1d(_phase + _time * flicker_speed * 10.0) # -1..1
	energy = intensity * maxf(0.0, 1.0 + flicker_amount * n)
	texture_scale = _base_scale * (1.0 + flicker_radius * n)

## Escreve os valores do Inspector nos campos nativos da luz
func _apply() -> void:
	if not is_node_ready():
		return # carregando a cena: o _ready aplica uma vez só, com todos os valores
	color = light_color
	energy = intensity
	texture = _get_texture()
	_last_world_scale = _world_scale()
	_base_scale = radius * 2.0 / _texture_size() / _last_world_scale
	texture_scale = _base_scale
	range_item_cull_mask = 3 if affects_characters else 1
	shadow_enabled = cast_shadows
	shadow_item_cull_mask = 1 # os oclusores das paredes ficam na camada 1
	shadow_filter = Light2D.SHADOW_FILTER_PCF5
	queue_redraw()

func _world_scale() -> float:
	if not is_inside_tree():
		return 1.0
	var s := absf(global_transform.get_scale().x)
	return s if s > 0.0001 else 1.0

# ==============================================================================
# TEXTURA (gerada, com cache)
# ==============================================================================
## Lado da textura gerada (o cone precisa de mais resolução nas bordas)
func _texture_size() -> int:
	return TEX_SIZE

func _texture_key() -> String:
	return "point_%.2f" % softness

func _get_texture() -> Texture2D:
	var key := _texture_key()
	if not _textures.has(key):
		var size := _texture_size()
		var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var half := size * 0.5
		for y in size:
			for x in size:
				var v := (Vector2(x, y) + Vector2(0.5, 0.5) - Vector2(half, half)) / half
				var f := _texel(v)
				image.set_pixel(x, y, Color(f, f, f, 1.0))
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

## Brilho (0..1) de um ponto da textura. v vai de -1 a 1 (centro = 0)
func _texel(v: Vector2) -> float:
	return _radial(v.length())

func _radial(r: float) -> float:
	if r >= 1.0:
		return 0.0
	var f := 1.0 - smoothstep(1.0 - softness, 1.0, r)
	return pow(f, 1.5) # cai mais natural que linear, sem apagar cedo demais
