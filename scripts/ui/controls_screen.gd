extends Control
class_name ControlsScreen

# Tela única de controles, reaproveitada pelo menu principal e pelo pause (TDD 12).
# As teclas são lidas do InputMap: se mudar um atalho no Project Settings, a tela acompanha.
#
# Layout (E12): teclado e mouse desenhados (as teclas usadas pintadas pela categoria) e a legenda
# em 3 colunas embaixo. Tudo com tamanho FIXO e a fonte do projeto, sem depender da largura do
# texto nem da fonte/nome de tecla do sistema: no Windows exportado o alinhamento quebrava.

signal closed

# cores das categorias, na paleta do jogo (fundo escuro, dourado)
const MOVE := Color(0.33, 0.64, 0.68)
const COMBAT := Color(0.80, 0.46, 0.21)
const WOLF := Color(0.87, 0.69, 0.30)
const SYSTEM := Color(0.45, 0.52, 0.68)
const GOLD := Color(0.93, 0.78, 0.47)
const FONT := preload("res://assets/fonts/public_pixel.ttf")

const LEGEND_COLUMNS := 3
const LEGEND_CELL := Vector2(320, 26)

# [ações (ou "MOUSE"), descrição, cor da tecla]. Ordem = linha a linha da legenda (3 colunas)
var _entries := [
	[["skill_1", "skill_2", "skill_3"], "Habilidades do lobo", WOLF],
	[["move_up", "move_left", "move_down", "move_right"], "Mover", MOVE],
	[["sprint"], "Correr", MOVE],
	[["dodge"], "Esquivar", MOVE],
	[["use_consumable"], "Usar item (segure: trocar)", COMBAT],
	[["interact"], "Interagir / conversar", SYSTEM],
	[["inventory"], "Inventário", SYSTEM],
	[["reload"], "Recarregar", COMBAT],
	[["wolf_menu"], "Menu de comando do lobo", WOLF],
	[["wolf_recall"], "Chamar o lobo", WOLF],
	[["switch_weapon"], "Trocar arma", COMBAT],
	[["pause"], "Pausar", SYSTEM],
	[["MOUSE"], "Mirar", COMBAT],
	[["fire"], "Atirar / atacar", COMBAT],
	[["wolf_cancel"], "Cancelar mira / limpar fila", WOLF],
]

@onready var content: VBoxContainer = $Center/Panel/VBox/Content
@onready var back_button: Button = $Center/Panel/VBox/Back

func _ready() -> void:
	back_button.pressed.connect(close)
	_build()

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

func _build() -> void:
	# cor de cada tecla/botão usado (a 1ª entrada que usa a tecla manda)
	var key_colors := {}   # Key -> Color
	var mouse_colors := {} # MouseButton -> Color
	for entry in _entries:
		for action in entry[0]:
			if not InputMap.has_action(action):
				continue
			for event in InputMap.action_get_events(action):
				if event is InputEventKey:
					var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
					if not key_colors.has(code):
						key_colors[code] = entry[2]
				elif event is InputEventMouseButton and not mouse_colors.has(event.button_index):
					mouse_colors[event.button_index] = entry[2]

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 28)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(top)
	top.add_child(_section("Teclado", KeyboardDrawing.new(key_colors)))
	top.add_child(_section("Mouse", MouseDrawing.new(mouse_colors, COMBAT)))

	var legend := GridContainer.new()
	legend.columns = LEGEND_COLUMNS
	legend.add_theme_constant_override("h_separation", 12)
	legend.add_theme_constant_override("v_separation", 8)
	legend.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(legend)
	for entry in _entries:
		legend.add_child(_legend_cell(entry[0], entry[1], entry[2]))

	var note := _label("No menu do lobo (%s) o tempo desacelera: %s move o lobo, %s ataca (vários cliques = fila), %s faz o lobo avançar e 1, 2, 3 usam as habilidades." % [
		UIKeys.key_name(&"wolf_menu"), _keys_text(["move_up", "move_left", "move_down", "move_right"]),
		UIKeys.key_name(&"fire"), UIKeys.key_name(&"dodge")], 10, WOLF.lightened(0.25))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size = Vector2(LEGEND_COLUMNS * LEGEND_CELL.x, 0)
	note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(note)

func _section(title: String, body: Control) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	header.add_child(Diamond.new())
	header.add_child(_label(title, 12, GOLD))
	box.add_child(header)
	box.add_child(body)
	return box

func _legend_cell(keys: Array, description: String, color: Color) -> Control:
	var cell := HBoxContainer.new()
	cell.custom_minimum_size = LEGEND_CELL
	cell.add_theme_constant_override("separation", 4)
	for key in keys:
		var text := "MOUSE" if key == "MOUSE" else UIKeys.key_name(key)
		var cap := UIKeys.make_keycap(text, color)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.add_child(cap)
	var label := _label(description, 10, Color(0.88, 0.84, 0.76))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# sem largura mínima: a célula tem largura fixa e o texto ocupa o que sobrar (quebra linha)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_child(_spacer(2))
	cell.add_child(label)
	return cell

func _keys_text(actions: Array) -> String:
	var parts := PackedStringArray()
	for a in actions:
		parts.append(UIKeys.key_name(a))
	return "".join(parts)

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 0)
	return label

func _spacer(width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = width
	return c

# ==============================================================================
# DESENHOS (tamanho fixo, desenhados no _draw: não dependem de container nem de fonte do sistema)
# ==============================================================================

## Losango dourado dos títulos das seções
class Diamond extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(8, 14)
	func _draw() -> void:
		var c := Vector2(4, 7)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)]), GOLD)

## Tecla desenhada: face na cor, base mais escura (altura da tecla), texto escuro centralizado
static func draw_key(canvas: CanvasItem, rect: Rect2, color: Color, text := "", font_size := 12) -> void:
	canvas.draw_rect(rect, color.darkened(0.45))
	var face := Rect2(rect.position, rect.size - Vector2(0, 4))
	canvas.draw_rect(face, color)
	canvas.draw_rect(Rect2(face.position, Vector2(face.size.x, 2)), color.lightened(0.18))
	canvas.draw_rect(rect, color.darkened(0.6), false, 1.0)
	if text == "":
		return
	var size := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pos := face.get_center() + Vector2(-size.x / 2.0, FONT.get_ascent(font_size) / 2.0 - 1.0)
	canvas.draw_string(FONT, pos.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.07, 0.05, 0.04))

## Teclado ABNT/ANSI simplificado (15 unidades por linha). Só as teclas usadas têm nome e cor
class KeyboardDrawing extends Control:
	const UNIT := 36.0
	const GAP := 4.0
	const PAD := 10.0
	const BLANK := Color(0.17, 0.15, 0.16)
	# [tecla física, nome desenhado, largura em unidades]
	const ROWS := [
		[[KEY_ESCAPE, "ESC", 1], [KEY_1, "1", 1], [KEY_2, "2", 1], [KEY_3, "3", 1], [KEY_4, "4", 1], [KEY_5, "5", 1], [KEY_6, "6", 1], [KEY_7, "7", 1], [KEY_8, "8", 1], [KEY_9, "9", 1], [KEY_0, "0", 1], [KEY_MINUS, "-", 1], [KEY_EQUAL, "=", 1], [KEY_BACKSPACE, "", 2]],
		[[KEY_TAB, "TAB", 1.5], [KEY_Q, "Q", 1], [KEY_W, "W", 1], [KEY_E, "E", 1], [KEY_R, "R", 1], [KEY_T, "T", 1], [KEY_Y, "Y", 1], [KEY_U, "U", 1], [KEY_I, "I", 1], [KEY_O, "O", 1], [KEY_P, "P", 1], [KEY_BRACKETLEFT, "", 1], [KEY_BRACKETRIGHT, "", 1], [KEY_BACKSLASH, "", 1.5]],
		[[KEY_CAPSLOCK, "", 1.75], [KEY_A, "A", 1], [KEY_S, "S", 1], [KEY_D, "D", 1], [KEY_F, "F", 1], [KEY_G, "G", 1], [KEY_H, "H", 1], [KEY_J, "J", 1], [KEY_K, "K", 1], [KEY_L, "L", 1], [KEY_SEMICOLON, "", 1], [KEY_APOSTROPHE, "", 1], [KEY_ENTER, "", 2.25]],
		[[KEY_SHIFT, "SHIFT", 2.25], [KEY_Z, "Z", 1], [KEY_X, "X", 1], [KEY_C, "C", 1], [KEY_V, "V", 1], [KEY_B, "B", 1], [KEY_N, "N", 1], [KEY_M, "M", 1], [KEY_COMMA, "", 1], [KEY_PERIOD, "", 1], [KEY_SLASH, "", 1], [KEY_NONE, "", 2.75]],
		[[KEY_CTRL, "CTRL", 1.25], [KEY_META, "", 1.25], [KEY_ALT, "ALT", 1.25], [KEY_SPACE, "ESPAÇO", 6.25], [KEY_NONE, "", 1.25], [KEY_NONE, "", 1.25], [KEY_NONE, "", 1.25], [KEY_NONE, "", 1.25]],
	]
	var colors: Dictionary

	func _init(key_colors: Dictionary) -> void:
		colors = key_colors
		custom_minimum_size = Vector2(15 * UNIT + PAD * 2, ROWS.size() * (UNIT + GAP) - GAP + PAD * 2)

	func _draw() -> void:
		var frame := Rect2(Vector2.ZERO, custom_minimum_size)
		draw_rect(frame, Color(0.06, 0.05, 0.055))
		draw_rect(frame, Color(0.62, 0.5, 0.27), false, 2.0)
		for r in ROWS.size():
			var x := PAD
			var y := PAD + r * (UNIT + GAP)
			for key in ROWS[r]:
				var w: float = key[2] * UNIT
				var rect := Rect2(x, y, w - GAP, UNIT)
				var used: bool = key[0] != KEY_NONE and colors.has(key[0])
				var label_len := String(key[1]).length()
				ControlsScreen.draw_key(self, rect, colors[key[0]] if used else BLANK, key[1] if used else "", 12 if label_len <= 1 else 9)
				x += w

## Mouse com os botões usados pintados e as setas de mirar
class MouseDrawing extends Control:
	var colors: Dictionary
	var aim: Color

	func _init(button_colors: Dictionary, aim_color: Color) -> void:
		colors = button_colors
		aim = aim_color
		custom_minimum_size = Vector2(190, 5 * (KeyboardDrawing.UNIT + KeyboardDrawing.GAP) - KeyboardDrawing.GAP + KeyboardDrawing.PAD * 2)

	func _draw() -> void:
		var c := custom_minimum_size / 2.0
		var body := Rect2(c.x - 44, c.y - 74, 88, 148)
		var outline := Color(0.62, 0.5, 0.27)
		var shell := PackedVector2Array([
			body.position + Vector2(10, 0), body.position + Vector2(body.size.x - 10, 0),
			body.position + Vector2(body.size.x, 12), body.end - Vector2(0, 46),
			body.end - Vector2(18, 0), Vector2(body.position.x + 18, body.end.y),
			Vector2(body.position.x, body.end.y - 46), body.position + Vector2(0, 12),
		])
		draw_colored_polygon(shell, Color(0.12, 0.1, 0.11))
		draw_polyline(shell + PackedVector2Array([shell[0]]), outline, 2.0)
		var top := body.position + Vector2(8, 8)
		var bw := (body.size.x - 16 - 12) / 2.0
		ControlsScreen.draw_key(self, Rect2(top, Vector2(bw, 54)), colors.get(MOUSE_BUTTON_LEFT, KeyboardDrawing.BLANK))
		ControlsScreen.draw_key(self, Rect2(top + Vector2(bw + 12, 0), Vector2(bw, 54)), colors.get(MOUSE_BUTTON_RIGHT, KeyboardDrawing.BLANK))
		draw_rect(Rect2(c.x - 3, top.y + 12, 6, 22), colors.get(MOUSE_BUTTON_MIDDLE, Color(0.35, 0.31, 0.3)))
		draw_line(Vector2(body.position.x + 8, top.y + 60), Vector2(body.end.x - 8, top.y + 60), outline.darkened(0.3), 2.0)
		# setas de mirar (o mouse move a mira)
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var tip: Vector2 = c + dir * Vector2(body.size.x / 2.0 + 26, body.size.y / 2.0 + 14)
			var side: Vector2 = dir.orthogonal() * 7.0
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 10.0 + side, tip - dir * 10.0 - side]), aim)
