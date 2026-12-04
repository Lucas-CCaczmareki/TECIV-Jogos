extends ColorRect
class_name FogGate

# Névoa sobre uma passagem trancada (bloqueio sem porta visual de uma Room). Indica que a
# saída está temporariamente intransponível. A Room liga com a sala trancada e desliga
# quando ela é liberada. Fica como filho do CollisionShape2D do bloqueio, com o tamanho dele.

const SHADER := preload("res://scripts/shaders/fog_gate.gdshader")
const FADE_TIME := 0.6
## Quanto a névoa passa da borda do bloqueio (fração do tamanho), pra cobrir a emenda
const PAD := 0.15

var _tween: Tween

## A névoa do bloqueio (cria na primeira vez). null se o shape não for retangular
static func of(blocker: CollisionShape2D) -> FogGate:
	for child in blocker.get_children():
		if child is FogGate:
			return child
	var rect_shape := blocker.shape as RectangleShape2D
	if rect_shape == null:
		return null
	var fog := FogGate.new()
	fog.name = "FogGate"
	var size := rect_shape.size * (1.0 + PAD)
	fog.size = size
	fog.position = -size / 2.0
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog.z_index = 5
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	fog.material = mat
	fog.modulate.a = 0.0
	fog.visible = false
	blocker.add_child(fog)
	mat.set_shader_parameter(&"world_size", (size * blocker.global_scale).abs())
	return fog

## Liga (aparece em fade) ou desliga (some em fade). instant: sem fade (sala restaurada)
func set_active(active: bool, instant := false) -> void:
	if _tween:
		_tween.kill()
	if instant:
		visible = active
		modulate.a = 1.0 if active else 0.0
		return
	visible = true
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0 if active else 0.0, FADE_TIME)
	if not active:
		_tween.tween_callback(hide)
