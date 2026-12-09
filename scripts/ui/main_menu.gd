extends Control
class_name MainMenu

# Menu principal (TDD 12): Iniciar jogo, Selecionar fase, Controles, Som, Sair. Quem troca de tela é o Main.

signal start_pressed
signal phase_selected(phase: int) # 1, 2 ou 3 (Game.setup_phase)

@onready var start_button: Button = $Content/Start
@onready var controls_screen: ControlsScreen = $ControlsScreen
@onready var sound_screen: SoundScreen = $SoundScreen

## Música do menu (E13)
@export var music: AudioStream

func _ready() -> void:
	if music:
		Audio.play_music(music)
	start_button.pressed.connect(start_pressed.emit)
	$Content/Controls.pressed.connect(controls_screen.open)
	$Content/Sound.pressed.connect(sound_screen.open)
	$Content/Quit.pressed.connect(get_tree().quit)
	$Content/Phases.pressed.connect(_show_phases.bind(true))
	$PhaseSelect/Back.pressed.connect(_show_phases.bind(false))
	for i in 3:
		($PhaseSelect.get_node("Phase%d" % (i + 1)) as Button).pressed.connect(phase_selected.emit.bind(i + 1))
	controls_screen.closed.connect(start_button.grab_focus)
	sound_screen.closed.connect(($Content/Sound as Button).grab_focus)
	start_button.grab_focus()

func _show_phases(show: bool) -> void:
	$Content.visible = not show
	$PhaseSelect.visible = show
	if show:
		($PhaseSelect/Phase1 as Button).grab_focus()
	else:
		($Content/Phases as Button).grab_focus()
