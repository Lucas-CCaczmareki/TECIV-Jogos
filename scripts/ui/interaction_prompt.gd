extends Node2D
class_name InteractionPrompt

# Popup de interação sobre objetos do mundo ("Abrir [F]"), no estilo das HUDs.
# Também mostra avisos curtos (ex: "Esta porta está trancada").
# Fica sempre do mesmo tamanho na tela, seja qual for a escala da chunk e o zoom da câmera.

const THEME := preload("res://assets/ui/beastbond_theme.tres")

@export var text := "Interagir"
@export var action: StringName = &"interact"
@export var message_color := Color(0.95, 0.45, 0.38)
@export var message_time := 1.6

var _panel: PanelContainer
var _label: Label
var _key: Control
var _shown := false
var _messaging := false
var _tween: Tween
var _message_timer: SceneTreeTimer

func _ready() -> void:
	Lighting.unshaded_tree(self) # informação de jogo: visível no escuro
	visible = false
	z_as_relative = false
	z_index = 100 # por cima do mundo

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.042, 0.045, 0.92)
	style.border_color = Color(0.62, 0.5, 0.27)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 6
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 3

	_panel = PanelContainer.new()
	_panel.theme = THEME
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)

	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 10)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_label)
	_key = UIKeys.make_keycap(UIKeys.key_name(action))
	row.add_child(_key)

	_panel.resized.connect(_center)

# ancora pelo centro de baixo: o popup "sai" do ponto onde o nó está
func _center() -> void:
	_panel.position = Vector2(-_panel.size.x / 2.0, -_panel.size.y)

func set_shown(value: bool) -> void:
	_shown = value
	if _messaging:
		return # o aviso termina e depois volta pro estado certo
	if value:
		_show(text, Color.WHITE, true)
	else:
		_hide()

func flash_message(message: String) -> void:
	_messaging = true
	_show(message, message_color, false)
	_message_timer = get_tree().create_timer(message_time)
	var timer := _message_timer
	await timer.timeout
	if timer != _message_timer or not is_inside_tree():
		return # outro aviso começou depois deste
	_messaging = false
	set_shown(_shown)

func _show(label_text: String, color: Color, with_key: bool) -> void:
	_label.text = label_text
	_label.modulate = color
	_key.visible = with_key
	# 1 pixel do popup = 1 pixel da tela (desfaz escala da chunk e zoom da câmera)
	global_scale = Vector2.ONE / get_viewport().get_canvas_transform().get_scale()
	if not visible:
		visible = true
		_panel.modulate.a = 0.0
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_panel, "modulate:a", 1.0, 0.12)

func _hide() -> void:
	visible = false
