extends Control
class_name GameOverScreen

# Game over (TDD 12): disparada por Events.run_failed. Continuar chama Game.respawn()
# (quem decide isso é o HudManager, a tela só avisa).

signal continue_pressed
signal menu_pressed

@export var fade_duration := 1.2

@onready var title: Label = $Band/VBox/Title
@onready var reason_label: Label = $Band/VBox/Reason
@onready var buttons: HBoxContainer = $Band/VBox/Buttons
@onready var continue_button: Button = $Band/VBox/Buttons/Continue

func _ready() -> void:
	continue_button.pressed.connect(continue_pressed.emit)
	$Band/VBox/Buttons/Menu.pressed.connect(menu_pressed.emit)

# reason: &"player" ou &"companion"
func open(reason: StringName) -> void:
	reason_label.text = "O vínculo se rompeu." if reason == &"companion" else ""
	reason_label.visible = reason_label.text != ""
	show()

	# a faixa aparece devagar, e os botões só depois (evita clicar sem ver)
	modulate.a = 0.0
	buttons.modulate.a = 0.0
	_set_buttons_enabled(false)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, fade_duration)
	tween.tween_property(buttons, "modulate:a", 1.0, 0.4)
	tween.tween_callback(_set_buttons_enabled.bind(true))
	tween.tween_callback(continue_button.grab_focus)

func _set_buttons_enabled(value: bool) -> void:
	for button in buttons.get_children():
		(button as Button).disabled = not value
