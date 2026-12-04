extends Control
class_name ControlsScreen

# Tela única de controles, reaproveitada pelo menu principal e pelo pause (TDD 12).
# As teclas são lidas do InputMap: se mudar um atalho no Project Settings, a tela acompanha.

signal closed

const MOVE := Color(0.24, 0.55, 0.72)
const COMBAT := Color(0.78, 0.45, 0.18)
const WOLF := Color(0.42, 0.38, 0.78)
const SYSTEM := Color(0.38, 0.36, 0.34)

# [ações (ou texto fixo), descrição, cor da tecla]
var _entries := [
	[["move_up", "move_left", "move_down", "move_right"], "Mover", MOVE],
	[["sprint"], "Correr", MOVE],
	[["dodge"], "Esquivar", MOVE],
	[["MOUSE"], "Mirar", COMBAT],
	[["fire"], "Atirar / atacar", COMBAT],
	[["reload"], "Recarregar", COMBAT],
	[["switch_weapon"], "Trocar arma", COMBAT],
	[["wolf_menu"], "Menu do lobo (WASD move, Q fecha)", WOLF],
	[["fire"], "Lobo ataca (no menu; vários cliques = fila)", WOLF],
	[["skill_1", "skill_2", "skill_3"], "Habilidades do lobo (no menu)", WOLF],
	[["dodge"], "Esquiva do lobo (no menu)", WOLF],
	[["wolf_cancel"], "Cancelar mira / limpar fila de ataques (no menu)", WOLF],
	[["wolf_recall"], "Chamar o lobo (teleporta se não houver caminho)", WOLF],
	[["interact"], "Interagir", SYSTEM],
	[["use_consumable"], "Usar item", SYSTEM],
	[["inventory"], "Inventário", SYSTEM],
	[["pause"], "Pausar", SYSTEM],
]

@onready var rows: GridContainer = $Center/Panel/VBox/Rows
@onready var back_button: Button = $Center/Panel/VBox/Back

func _ready() -> void:
	back_button.pressed.connect(close)
	for entry in _entries:
		rows.add_child(_make_row(entry[0], entry[1], entry[2]))

func open() -> void:
	show()
	back_button.grab_focus()

func close() -> void:
	hide()
	closed.emit()

# ESC fecha só esta tela (ela recebe o input antes do pause/menu)
func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()

func _make_row(keys: Array, description: String, color: Color) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = 320
	row.add_theme_constant_override("separation", 6)
	for key in keys:
		if key == "+":
			var plus := Label.new()
			plus.text = "+"
			row.add_child(plus)
		else:
			row.add_child(UIKeys.make_keycap(UIKeys.key_name(key), color))
	var label := Label.new()
	label.text = description
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(label)
	return row
