extends Control
class_name MainMenu

# Menu principal (TDD 12): Iniciar jogo, Controles, Sair. Quem troca de tela é o Main.

signal start_pressed

@onready var start_button: Button = $Content/Start
@onready var controls_screen: ControlsScreen = $ControlsScreen

## Música do menu (E13)
@export var music: AudioStream

func _ready() -> void:
	if music:
		Audio.play_music(music)
	start_button.pressed.connect(start_pressed.emit)
	$Content/Controls.pressed.connect(controls_screen.open)
	$Content/Quit.pressed.connect(get_tree().quit)
	controls_screen.closed.connect(start_button.grab_focus)
	start_button.grab_focus()
