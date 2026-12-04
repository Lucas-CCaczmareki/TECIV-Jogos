extends Control
class_name CutsceneScreen

# Uma única tela lê qualquer CutsceneData (TDD 12/13): imagem, caixa de texto e botão de pular.
# Clique / espaço / enter: completa o texto, depois avança. ESC ou "Pular" encerra.

signal finished

@export var chars_per_second := 45.0
@export var fade_time := 0.35

@onready var image: TextureRect = $Image
@onready var text_label: Label = $TextBox/Text
@onready var next_hint: Label = $TextBox/Next

var _pages: Array[CutscenePage] = []
var _index := -1
var _typing: Tween
var _done := false

func _ready() -> void:
	$Skip.pressed.connect(_finish)
	var blink := create_tween().set_loops()
	blink.tween_property(next_hint, "modulate:a", 0.2, 0.5)
	blink.tween_property(next_hint, "modulate:a", 1.0, 0.5)

func play(data: CutsceneData) -> void:
	_pages = data.pages if data else []
	_index = -1
	_next()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("dodge"):
		get_viewport().set_input_as_handled()
		_advance()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()

func _advance() -> void:
	if _typing and _typing.is_running():
		_typing.kill()
		text_label.visible_ratio = 1.0
		next_hint.show()
	else:
		_next()

func _next() -> void:
	_index += 1
	if _index >= _pages.size():
		_finish()
		return
	var page := _pages[_index]

	next_hint.hide()
	text_label.text = page.text
	text_label.visible_ratio = 0.0

	if image.texture != page.image:
		var fade := create_tween()
		if image.texture:
			fade.tween_property(image, "modulate:a", 0.0, fade_time)
		fade.tween_callback(func(): image.texture = page.image)
		fade.tween_property(image, "modulate:a", 1.0, fade_time)

	_typing = create_tween()
	_typing.tween_property(text_label, "visible_ratio", 1.0, maxf(page.text.length() / chars_per_second, 0.05))
	_typing.tween_callback(next_hint.show)

func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
