extends PanelContainer
class_name TutorialPopup

# Dicas de controle (GDD 06) no topo da tela, sem pausar o jogo. Quem pede: Events.tutorial_requested
# (TutorialZone no mapa, World quando ganha arma/item, Chunk1 quando o lobo entra).
# Cada dica aparece uma vez por partida (Game.tutorials_seen); as teclas vêm do InputMap (UIKeys).

## Tempo de cada dica na tela (segundos reais, sem contar os fades)
@export var show_time := 7.0
@export var fade_time := 0.35

const MOVE: Array[StringName] = [&"move_up", &"move_left", &"move_down", &"move_right"]
const SKILLS: Array[StringName] = [&"skill_1", &"skill_2", &"skill_3"]
# id -> [título, [[ações], texto], ...]
var TUTORIALS := {
	&"move": ["Controles", [[MOVE, "andar"], [[&"dodge"], "esquivar (passa pelos ataques)"], [[&"sprint"], "correr"], [[&"interact"], "interagir"]]],
	&"shoot": ["Primeira arma", [[[&"fire"], "atirar (mira com o mouse)"], [[&"reload"], "recarregar"]]],
	&"switch": ["Arma nova", [[[&"switch_weapon"], "trocar de arma"]]],
	&"wolf": ["O lobo está com você", [[[&"wolf_menu"], "abre/fecha o menu do lobo (o tempo desacelera)"], [MOVE, "no menu: move o lobo"], [[&"fire"], "no menu: clique num inimigo pra atacar"], [SKILLS, "no menu: skills do lobo (mouse em cima mostra o que fazem)"], [[&"wolf_recall"], "chama o lobo de volta"]]],
	&"item": ["Itens", [[[&"use_consumable"], "toque: usa o item ativo"], [[&"use_consumable"], "segure: roda pra escolher o ativo (mouse + solte)"], [[&"inventory"], "inventário: equipe até 4 itens"]]],
}

var _queue: Array[StringName] = []
var _box: VBoxContainer
var _tween: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE # parado no pause e nas conversas
	theme = ItemTooltip.THEME
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.042, 0.045, 0.88)
	style.border_color = Color(0.62, 0.5, 0.27)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)
	modulate.a = 0.0
	visible = false
	Events.tutorial_requested.connect(request)

func request(id: StringName) -> void:
	if not TUTORIALS.has(id) or Game.tutorials_seen.has(id) or id in _queue:
		return
	Game.tutorials_seen[id] = true
	_queue.append(id)
	if not visible:
		_show_next()

func _show_next() -> void:
	if _queue.is_empty():
		visible = false
		return
	var id: StringName = _queue.pop_front()
	_build(TUTORIALS[id])
	visible = true
	_place.call_deferred()
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "modulate:a", 1.0, fade_time).from(0.0)
	_tween.tween_interval(show_time)
	_tween.tween_property(self, "modulate:a", 0.0, fade_time)
	_tween.tween_callback(_show_next)

func _build(data: Array) -> void:
	for child in _box.get_children():
		child.queue_free()
	var title := Label.new()
	title.text = data[0]
	title.add_theme_font_override("font", ItemTooltip.TITLE_FONT)
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	_box.add_child(title)
	for line in data[1]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		for action in line[0]:
			row.add_child(UIKeys.make_keycap(UIKeys.key_name(action)))
		var text := Label.new()
		text.text = "  " + line[1]
		text.add_theme_font_override("font", ItemTooltip.TITLE_FONT)
		text.add_theme_font_size_override("font_size", 9)
		text.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78))
		row.add_child(text)
		_box.add_child(row)

# no topo, no meio (as barras ficam à esquerda e os avisos à direita)
func _place() -> void:
	reset_size()
	var screen := get_viewport_rect().size
	position = Vector2((screen.x - size.x) / 2.0, 96.0)
