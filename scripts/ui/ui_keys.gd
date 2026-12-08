extends RefCounted
class_name UIKeys

# Helpers de interface pra mostrar teclas (tela de controles, popups de interação).
# As teclas vêm do InputMap: mudar o atalho no Project Settings atualiza tudo.

const COMBAT_COLOR := Color(0.78, 0.45, 0.18)

static func key_name(action: StringName) -> String:
	if not InputMap.has_action(action):
		return String(action)
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			return keycode_name(code)
		if event is InputEventMouseButton:
			match event.button_index:
				MOUSE_BUTTON_LEFT: return "CLIQUE ESQ."
				MOUSE_BUTTON_RIGHT: return "CLIQUE DIR."
			return "MOUSE %d" % event.button_index
	return "?"

## Nome fixo da tecla. Não usa OS.get_keycode_string pras teclas comuns: o nome dele muda com o
## sistema e o layout do teclado (no Windows exportado a tela de controles desalinhava)
static func keycode_name(code: Key) -> String:
	if (code >= KEY_A and code <= KEY_Z) or (code >= KEY_0 and code <= KEY_9):
		return char(code)
	match code:
		KEY_SPACE: return "ESPAÇO"
		KEY_ESCAPE: return "ESC"
		KEY_TAB: return "TAB"
		KEY_SHIFT: return "SHIFT"
		KEY_CTRL: return "CTRL"
		KEY_ALT: return "ALT"
		KEY_ENTER: return "ENTER"
		KEY_BACKSPACE: return "BACKSPACE"
		KEY_CAPSLOCK: return "CAPS"
		KEY_UP: return "SETA CIMA"
		KEY_DOWN: return "SETA BAIXO"
		KEY_LEFT: return "SETA ESQ."
		KEY_RIGHT: return "SETA DIR."
	return OS.get_keycode_string(code).to_upper()

# tecla "pintada": fundo na cor, borda clara e a base mais grossa (altura da tecla)
static func make_keycap(text: String, color := COMBAT_COLOR, font_size := 10) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = color.darkened(0.35)
	style.border_color = color.lightened(0.15)
	style.set_border_width_all(1)
	style.border_width_bottom = 3
	style.set_corner_radius_all(2)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 2
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", style)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 0)
	cap.add_child(label)
	return cap
