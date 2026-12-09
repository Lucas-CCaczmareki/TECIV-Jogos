extends Control
class_name DialogueScreen

# Tela de uma conversa (DialogueData), criada pela HudManager. Com imagens é uma cutscene
# (fundo preto, imagem inteira com barras, caixa embaixo); sem, só a caixa sobre o jogo.

@export var fade_time := 0.3

var box: DialogueBox
var _black: ColorRect
var _image: TextureRect

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_black)
	_image = TextureRect.new()
	_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_image)
	box = DialogueBox.new()
	# mesma faixa da caixa da cutscene (15% a 85% da largura, embaixo)
	box.anchor_left = 0.15
	box.anchor_right = 0.85
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_top = -190.0
	box.offset_bottom = -26.0
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(box)
	hide()

## Mostra a conversa inteira; devolve a opção escolhida (-1 sem pergunta)
func play(data: DialogueData) -> int:
	var cutscene := not data.images.is_empty()
	_black.visible = cutscene
	_image.visible = cutscene
	_image.texture = null
	mouse_filter = Control.MOUSE_FILTER_STOP if cutscene else Control.MOUSE_FILTER_IGNORE
	# dica do lobo (não pausa): caixa passiva e mais estreita, sem cobrir as HUDs dos cantos
	box.passive = not data.pause_game
	box.anchor_left = 0.27 if box.passive else 0.15
	box.anchor_right = 0.73 if box.passive else 0.85
	box.offset_top = -130.0 if box.passive else -190.0
	Audio.play_ui(Audio.dialogue_open)
	show()
	for i in data.lines.size():
		if cutscene and i < data.images.size():
			_set_image(data.images[i])
		await box.say(data.speaker, data.lines[i], data.auto_advance)
	if cutscene and data.lines.is_empty():
		_set_image(data.images[0])
	var choice := -1
	if data.question != "":
		choice = await box.choose(data.question, data.options, data.speaker)
	hide()
	return choice

func _set_image(texture: Texture2D) -> void:
	if _image.texture == texture:
		return
	if _image.texture == null:
		_image.texture = texture
		return
	var fade := create_tween()
	fade.tween_property(_image, "modulate:a", 0.0, fade_time)
	fade.tween_callback(func(): _image.texture = texture)
	fade.tween_property(_image, "modulate:a", 1.0, fade_time)
