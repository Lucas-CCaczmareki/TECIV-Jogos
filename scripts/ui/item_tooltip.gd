extends PanelContainer
class_name ItemTooltip

# Popup de descrição ao passar o mouse nos slots do inventário (itens, armas, permanentes e
# skills), no estilo das HUDs (fundo escuro, borda dourada). Os slots devolvem isto no
# _make_custom_tooltip do Godot (só aparece se o slot tiver tooltip_text).

const THEME := preload("res://assets/ui/beastbond_theme.tres")
const TITLE_FONT := preload("res://assets/fonts/public_pixel.ttf")
const WIDTH := 280.0

static func make(title: String, body: String, accent := Color(0.95, 0.82, 0.45)) -> ItemTooltip:
	var tip := ItemTooltip.new()
	tip.theme = THEME
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.042, 0.045, 0.96)
	style.border_color = Color(0.62, 0.5, 0.27)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 4
	tip.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	tip.add_child(box)
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_override("font", TITLE_FONT)
	title_label.add_theme_font_size_override("font_size", 12)
	title_label.add_theme_color_override("font_color", accent)
	box.add_child(title_label)
	if body != "":
		var body_label := Label.new()
		body_label.text = body
		body_label.add_theme_font_override("font", TITLE_FONT) # pixel.ttf não tem acentos
		body_label.add_theme_font_size_override("font_size", 9)
		body_label.add_theme_color_override("font_color", Color(0.85, 0.82, 0.76))
		body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_label.custom_minimum_size = Vector2(WIDTH, 0)
		box.add_child(body_label)
	return tip
