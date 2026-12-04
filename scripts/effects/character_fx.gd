extends RefCounted
class_name CharacterFX

# Efeitos visuais de um personagem (dano, stun, congelado, esquiva...). Padrão único:
# todo efeito é um parâmetro do shader character_fx (scripts/shaders/), animado por tween.
# O Character cria um em _ready() pro damage_flash_target (Player, Companion e inimigos).
#
# Uso:
#   fx.flash(Color.RED, 0.4)              pisca e volta
#   fx.set_effect(CharacterFX.STUN, 0.6)  liga um efeito contínuo (0 desliga)
#   fx.set_effect(CharacterFX.FADE, 0.0, 0.2)  com fade_time: transição suave

const SHADER := preload("res://scripts/shaders/character_fx.gdshader")

# nomes dos efeitos contínuos = nomes dos uniforms do shader
const TINT := &"tint_strength"
const STUN := &"stun_strength"
const FADE := &"fade"

static var _material: ShaderMaterial # um material pra todos (os valores são por instância)

var target: CanvasItem
var _tweens := {} # parâmetro -> Tween em andamento (um novo cancela o anterior)

func _init(item: CanvasItem) -> void:
	target = item
	if target == null:
		return
	if target.material == null:
		if _material == null:
			_material = ShaderMaterial.new()
			_material.shader = SHADER
		target.material = _material
	elif not (target.material is ShaderMaterial and target.material.shader == SHADER):
		push_warning("CharacterFX: '%s' já tem outro material; efeitos desligados." % target.get_path())
		target = null

## Pisca na cor (multiplica: Color.RED avermelha, cores > 1 clareiam) e volta em duration.
## real_time: ignora a câmera lenta do menu do lobo
func flash(color: Color, duration: float, real_time := false) -> void:
	if not _valid():
		return
	target.set_instance_shader_parameter(&"flash_color", color)
	_apply(&"flash_strength", 1.0)
	_tween_to(&"flash_strength", 0.0, duration, real_time)

## Liga/desliga um efeito contínuo (TINT, STUN, FADE). fade_time > 0 faz a transição suave
func set_effect(effect: StringName, strength: float, fade_time := 0.0, real_time := false) -> void:
	if not _valid():
		return
	if fade_time <= 0.0:
		_kill_tween(effect)
		_apply(effect, strength)
	else:
		_tween_to(effect, strength, fade_time, real_time)

func set_tint_color(color: Color) -> void:
	if _valid():
		target.set_instance_shader_parameter(&"tint_color", color)

func get_effect(effect: StringName) -> float:
	if not _valid():
		return 0.0
	var value = target.get_instance_shader_parameter(effect)
	return value if value != null else 0.0

func _valid() -> bool:
	return is_instance_valid(target)

func _apply(param: StringName, value: float) -> void:
	target.set_instance_shader_parameter(param, value)

func _tween_to(param: StringName, value: float, duration: float, real_time: bool) -> void:
	_kill_tween(param)
	var tween := target.create_tween().set_ignore_time_scale(real_time)
	tween.tween_method(func(v: float): _apply(param, v), get_effect(param), value, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tweens[param] = tween

func _kill_tween(param: StringName) -> void:
	var tween: Tween = _tweens.get(param)
	if tween and tween.is_valid():
		tween.kill()
	_tweens.erase(param)
