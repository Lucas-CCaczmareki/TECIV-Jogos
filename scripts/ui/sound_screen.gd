extends Control
class_name SoundScreen

# Tela de som, reaproveitada pelo menu principal e pelo pause (como a ControlsScreen).
# Cada slider ajusta um bus pelo Audio (autoload), por cima da mixagem padrão, e o Audio salva
# em user://settings.cfg. 100% = a mixagem do jogo.

signal closed

## [bus, nome mostrado]
const ROWS := [
	[&"Master", "Geral"],
	[&"Music", "Música"],
	[&"Ambience", "Ambiente"],
	[&"SFX", "Efeitos"],
]

@onready var rows_box: VBoxContainer = $Center/Panel/VBox/Rows
@onready var back_button: Button = $Center/Panel/VBox/Back

var _sliders := {} # bus -> HSlider
var _values := {}  # bus -> Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # abre com o jogo pausado
	back_button.pressed.connect(close)
	_build()

func open() -> void:
	for bus in _sliders:
		(_sliders[bus] as HSlider).set_value_no_signal(Audio.get_volume(bus) * 100.0)
		_update_label(bus)
	show()
	(_sliders[ROWS[0][0]] as HSlider).grab_focus()

func close() -> void:
	hide()
	closed.emit()

# ESC fecha só esta tela (ela recebe o input antes do pause/menu)
func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()

func _build() -> void:
	for row in ROWS:
		var bus: StringName = row[0]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 16)
		var name_label := Label.new()
		name_label.text = row[1]
		name_label.custom_minimum_size = Vector2(160, 0)
		line.add_child(name_label)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 5
		slider.custom_minimum_size = Vector2(320, 32)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_slider_changed.bind(bus))
		line.add_child(slider)
		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(70, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(value_label)
		rows_box.add_child(line)
		_sliders[bus] = slider
		_values[bus] = value_label

func _on_slider_changed(value: float, bus: StringName) -> void:
	Audio.set_volume(bus, value / 100.0)
	_update_label(bus)

func _update_label(bus: StringName) -> void:
	(_values[bus] as Label).text = "%d%%" % roundi(Audio.get_volume(bus) * 100.0)
