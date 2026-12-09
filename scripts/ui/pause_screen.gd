extends Control
class_name PauseScreen

# Tela de pause (TDD 12). Só mostra e avisa por signal: quem pausa/despausa é o HudManager.

signal resume_pressed
signal controls_pressed
signal sound_pressed
signal restart_pressed
signal quit_pressed

@onready var objective_label: Label = $Center/VBox/Objective
@onready var resume_button: Button = $Center/VBox/Resume

func _ready() -> void:
	resume_button.pressed.connect(resume_pressed.emit)
	$Center/VBox/Controls.pressed.connect(controls_pressed.emit)
	$Center/VBox/Sound.pressed.connect(sound_pressed.emit)
	$Center/VBox/Restart.pressed.connect(restart_pressed.emit)
	$Center/VBox/Quit.pressed.connect(quit_pressed.emit)

func open(objective: String) -> void:
	objective_label.text = "Objetivo: " + objective if objective != "" else ""
	objective_label.visible = objective != ""
	show()
	focus_default()

func focus_default() -> void:
	resume_button.grab_focus()
