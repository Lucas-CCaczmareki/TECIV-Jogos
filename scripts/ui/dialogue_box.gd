extends PanelContainer
class_name DialogueBox

# Caixa de diálogo (TDD 13), no estilo das HUDs: nome de quem fala, texto em máquina de escrever
# (como a CutsceneScreen) e, numa pergunta, os botões das opções.
# Clique, espaço/enter ou a tecla de interagir: completa o texto, depois avança.
# Uso (await): say(nome, texto) e choose(pergunta, opções) -> índice.

signal _advanced
signal _chosen(index: int)

const THEME := preload("res://assets/ui/beastbond_theme.tres")
const FONT := preload("res://assets/fonts/public_pixel.ttf") # pixel.ttf não tem acentos
const GOLD := Color(0.95, 0.82, 0.45)

@export var chars_per_second := 45.0
## A cada quantas letras toca o Audio.dialogue_blip (máquina de escrever)
@export var blip_every := 3

var _speaker: Label
var _text: Label
var _next: Label
var _options: HBoxContainer
var _typing: Tween
var _waiting := false
var _auto_timer: SceneTreeTimer
var _blip_chars := 0
## Fala que não pausa o jogo (dicas): some sozinha, não pega clique nem tecla (o jogo continua usando)
var passive := false:
	set(value):
		passive = value
		mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP

func _init() -> void:
	theme = THEME
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.042, 0.045, 0.95)
	style.border_color = Color(0.62, 0.5, 0.27)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(14)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 4
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_speaker = _label(12, GOLD)
	box.add_child(_speaker)
	_text = _label(12, Color(0.92, 0.9, 0.85))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(0, 54)
	box.add_child(_text)
	_options = HBoxContainer.new()
	_options.alignment = BoxContainer.ALIGNMENT_CENTER
	_options.add_theme_constant_override("separation", 24)
	box.add_child(_options)
	_next = _label(12, GOLD)
	_next.text = ">"
	_next.size_flags_horizontal = Control.SIZE_SHRINK_END
	box.add_child(_next)

func _ready() -> void:
	var blink := create_tween().set_loops()
	blink.tween_property(_next, "modulate:a", 0.2, 0.5)
	blink.tween_property(_next, "modulate:a", 1.0, 0.5)

func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

## Mostra uma fala e espera o jogador avançar (ou auto_advance segundos, se > 0)
func say(speaker: String, text: String, auto_advance := 0.0) -> void:
	_clear_options()
	_speaker.text = speaker
	_speaker.visible = speaker != ""
	_text.text = text
	_text.visible_ratio = 0.0
	_blip_chars = 0
	_next.hide()
	_typing = create_tween()
	_typing.tween_property(_text, "visible_ratio", 1.0, maxf(text.length() / chars_per_second, 0.05))
	_typing.tween_callback(_next.show)
	_waiting = true
	if auto_advance > 0.0:
		_auto_timer = get_tree().create_timer(auto_advance + text.length() / chars_per_second, true)
		var timer := _auto_timer
		timer.timeout.connect(func(): if timer == _auto_timer and _waiting: _finish_line())
	await _advanced

## Pergunta com botões; devolve o índice escolhido
func choose(question: String, options: PackedStringArray, speaker := "") -> int:
	_speaker.text = speaker
	_speaker.visible = speaker != ""
	_text.text = question
	_text.visible_ratio = 1.0
	_next.hide()
	_waiting = false
	_clear_options()
	for i in options.size():
		var button := Button.new()
		button.text = options[i]
		button.custom_minimum_size = Vector2(110, 36)
		button.add_theme_font_override("font", FONT)
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(func(): _chosen.emit(i))
		_options.add_child(button)
	if _options.get_child_count() > 0:
		(_options.get_child(0) as Button).grab_focus.call_deferred()
	var index: int = await _chosen
	_clear_options()
	return index

func _process(_delta: float) -> void:
	if _typing == null or not _typing.is_running():
		return
	var shown := _text.get_total_character_count() * _text.visible_ratio
	if shown - _blip_chars >= blip_every:
		_blip_chars = int(shown)
		Audio.play_ui(Audio.dialogue_blip)

func _clear_options() -> void:
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_advance()

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _waiting or passive:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("interact") or event.is_action_pressed("dodge"):
		get_viewport().set_input_as_handled()
		_advance()

func _advance() -> void:
	if not _waiting:
		return
	if _typing and _typing.is_running():
		_typing.kill()
		_text.visible_ratio = 1.0
		_next.show()
	else:
		_finish_line()

## Encerra a fala atual na hora (botão Pular da cutscene)
func skip_line() -> void:
	if not _waiting:
		return
	if _typing:
		_typing.kill()
	_finish_line()

func _finish_line() -> void:
	_waiting = false
	_auto_timer = null
	_advanced.emit()
