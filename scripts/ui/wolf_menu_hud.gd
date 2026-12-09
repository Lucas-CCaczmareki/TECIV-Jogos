extends Control
class_name WolfMenuHUD

# HUD do menu de comandos do lobo (GDD 11, TDD 12): relógio de Vínculo, botão "Encerrar",
# botões das skills e barra de Vínculo. Layout na cena WolfMenuHUD.tscn.
# O mundo escurece pelo CanvasModulate do World; a HUD de jogo, pelo HudManager.
# Não conhece o lobo: o HudManager liga tudo em bind() e repassa os botões por signal (TDD 04).
#
# Contextual: o WolfCommandController manda o contexto (context_changed) e a HUD mostra
# o motivo de cada skill estar indisponível, uma dica junto ao cursor com o que o clique/tecla
# faz no alvo sob ele e a prévia do custo na barra de Vínculo.

signal skill_pressed(index: int)
signal close_pressed

const SKILL_ACTIONS: Array[StringName] = [&"skill_1", &"skill_2", &"skill_3"]
const CURSOR_TIP_OFFSET := Vector2(22, 14)

@export var fade_time := 0.15

@onready var _content: Control = $Content
@onready var _clock: BondClock = $Content/ClockBox/BondClock
@onready var _close_button: Button = $Content/ClockBox/CloseButton
@onready var _bar: ProgressBar = $Content/Bottom/BondBar
@onready var _bar_label: Label = $Content/Bottom/BondBar/Value
@onready var _cost_preview: ColorRect = $Content/Bottom/BondBar/CostPreview
@onready var _warning: Label = $Warning
@onready var _aim_hint: Label = $Content/AimHint
@onready var _cursor_tip: Label = $Content/CursorTip
@onready var _keys_hint: Label = $Content/KeysHint # "Esquivar [Espaço]": com o mouse em cima, mostra o custo
# um botão por tecla (1, 2, 3); os que não têm skill equipada ficam escondidos
@onready var _skill_buttons: Array[Button] = [
	$Content/Bottom/Skills/Skill1, $Content/Bottom/Skills/Skill2, $Content/Bottom/Skills/Skill3,
]

var _skill_costs: Array[float] = []
var _skill_names: Array[String] = []
var _skill_descriptions: Array[String] = []
var _skill_tooltip: Control # descrição da skill com o mouse em cima do botão
var _skill_point: Array[bool] = [] # skill de destino (Atrair): a dica da mira muda
var _slot_reasons: Array[String] = [] # motivo de cada skill estar indisponível ("" = ok)
var _hover_cost := 0.0 # custo do que o clique faria (contexto)
var _hovered_button := -1
var _aiming_index := -1
var _dodge_cost := 0.0
var _hovering_dodge := false
var _tween: Tween
var _warning_tween: Tween

func _ready() -> void:
	# as teclas vêm do InputMap: mudar o atalho atualiza os textos
	_close_button.text = "Encerrar [%s]" % UIKeys.key_name(&"wolf_menu")
	_close_button.pressed.connect(func(): close_pressed.emit())
	_keys_hint.text = "Esquivar [%s]   Correr [%s]" % [UIKeys.key_name(&"dodge"), UIKeys.key_name(&"sprint")]
	_keys_hint.mouse_entered.connect(func(): _hovering_dodge = true)
	_keys_hint.mouse_exited.connect(func(): _hovering_dodge = false)
	for i in _skill_buttons.size():
		_skill_buttons[i].pressed.connect(func(): skill_pressed.emit(i))
		_skill_buttons[i].mouse_entered.connect(func():
			_hovered_button = i
			_show_skill_tooltip(i))
		_skill_buttons[i].mouse_exited.connect(func():
			if _hovered_button == i:
				_hovered_button = -1
			_hide_skill_tooltip())
		_skill_buttons[i].hide()

func _process(_delta: float) -> void:
	if not _content.visible:
		return
	if _cursor_tip.visible:
		_cursor_tip.position = get_global_mouse_position() - _content.global_position + CURSOR_TIP_OFFSET
	_update_cost_preview()

# ==============================================================================
# BIND (HudManager)
# ==============================================================================
## skills: [{"name": String, "cost": float, "icon": Texture2D}, ...] na ordem das teclas 1, 2, 3
func bind(stamina: StaminaComponent, skills: Array) -> void:
	_skill_costs.clear()
	_skill_names.clear()
	_skill_descriptions.clear()
	_skill_point.clear()
	_slot_reasons.clear()
	for i in _skill_buttons.size():
		var button := _skill_buttons[i]
		button.visible = i < skills.size()
		if not button.visible:
			continue
		var cost: float = skills[i]["cost"]
		button.icon = skills[i].get("icon")
		_skill_costs.append(cost)
		_skill_names.append(skills[i]["name"])
		_skill_descriptions.append(skills[i].get("description", ""))
		_skill_point.append(skills[i].get("aims_point", false))
		_slot_reasons.append("")

	if not stamina.stamina_changed.is_connected(_on_bond_changed):
		stamina.stamina_changed.connect(_on_bond_changed)
	_on_bond_changed(stamina.stamina, stamina.max_stamina) # já entrega o valor atual

func set_dodge_cost(cost: float) -> void:
	_dodge_cost = cost

func _on_bond_changed(current: float, maximum: float) -> void:
	_bar.max_value = maximum
	_bar.value = current
	_bar_label.text = "Vínculo  %d / %d" % [ceili(current), roundi(maximum)]
	_clock.ratio = current / maximum if maximum > 0.0 else 0.0
	_refresh_buttons()

# skill sem Vínculo suficiente (ou sem alvo, posição inválida...) fica apagada com o motivo
func _refresh_buttons() -> void:
	for i in _skill_costs.size():
		var reason := _slot_reasons[i] if i < _slot_reasons.size() else ""
		if reason == "" and _bar.value < _skill_costs[i]:
			reason = "Sem Vínculo"
		var button := _skill_buttons[i]
		button.disabled = reason != ""
		# sem texto de custo: o gasto aparece só na prévia da barra de Vínculo
		button.text = "%s  %s" % [UIKeys.key_name(SKILL_ACTIONS[i]), _skill_names[i]]
		if reason != "":
			button.text += "\n" + reason

# ==============================================================================
# CONTEXTO (WolfCommandController.context_changed)
# ==============================================================================
func set_context(context: Dictionary) -> void:
	_slot_reasons.assign(context.get("slots", []))
	_hover_cost = context.get("hover_cost", 0.0)
	_refresh_buttons()

	var lines: PackedStringArray = []
	for hint in context.get("hints", []):
		var text := "%s [%s]" % [hint["label"], UIKeys.key_name(hint["action"])]
		lines.append(text if hint["enabled"] else text + " (indisponível)")
	_cursor_tip.text = "\n".join(lines)
	_cursor_tip.visible = not lines.is_empty()

# trecho da barra que a ação vai gastar: botão sob o mouse > skill em mira > clique no alvo
func _update_cost_preview() -> void:
	var cost := 0.0
	if _hovered_button >= 0 and _hovered_button < _skill_costs.size():
		cost = _skill_costs[_hovered_button]
	elif _hovering_dodge:
		cost = _dodge_cost
	elif _aiming_index >= 0 and _aiming_index < _skill_costs.size():
		cost = _skill_costs[_aiming_index]
	else:
		cost = _hover_cost
	if cost <= 0.0 or _bar.max_value <= 0.0:
		_cost_preview.visible = false
		return
	var width := _bar.size.x
	var to_x := width * _bar.value / _bar.max_value
	var from_x := width * maxf(_bar.value - cost, 0.0) / _bar.max_value
	_cost_preview.visible = true
	_cost_preview.position = Vector2(from_x, 0.0)
	_cost_preview.size = Vector2(to_x - from_x, _bar.size.y)
	# não dá pra pagar: a prévia fica vermelha
	_cost_preview.color = Color(1.0, 0.95, 0.7, 0.55) if cost <= _bar.value else Color(0.95, 0.35, 0.3, 0.6)

# ==============================================================================
# ABRIR / FECHAR
# ==============================================================================
func open() -> void:
	_content.visible = true
	if _tween:
		_tween.kill()
	# câmera lenta: o fade usa tempo real
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(_content, "modulate:a", 1.0, fade_time).from(0.0)

func close() -> void:
	if _tween:
		_tween.kill()
	hide_aim()
	_cursor_tip.visible = false
	_hovered_button = -1
	_hide_skill_tooltip()
	_content.visible = false # some na hora: o jogador já voltou a controlar o personagem

# ==============================================================================
# MIRA (skills com alvo)
# ==============================================================================
func show_aim(index: int, _max_range: float) -> void:
	_aiming_index = index
	var skill_key := UIKeys.key_name(SKILL_ACTIONS[index])
	var point := index < _skill_point.size() and _skill_point[index]
	var what := "escolha o destino (uiva ao fechar o menu)" if point else "escolha o alvo"
	_aim_hint.text = "%s: %s  ·  Confirmar [%s / %s]  ·  Cancelar [%s]" % [
		_skill_names[index] if index < _skill_names.size() else "Skill", what,
		UIKeys.key_name(&"fire"), skill_key, UIKeys.key_name(&"wolf_cancel"),
	]
	_aim_hint.visible = true
	for i in _skill_buttons.size():
		_skill_buttons[i].modulate = Color.WHITE if i == index else Color(1, 1, 1, 0.45)

func hide_aim() -> void:
	_aiming_index = -1
	_aim_hint.visible = false
	for button in _skill_buttons:
		button.modulate = Color.WHITE

func show_warning(message := "Vínculo insuficiente") -> void:
	_warning.text = message
	if _warning_tween:
		_warning_tween.kill()
	_warning.modulate.a = 1.0
	_warning_tween = create_tween().set_ignore_time_scale(true)
	_warning_tween.tween_interval(0.9)
	_warning_tween.tween_property(_warning, "modulate:a", 0.0, 0.4)

# ==============================================================================
# DESCRIÇÃO DA SKILL (mouse em cima do botão)
# ==============================================================================
# feito aqui e não com o tooltip do Godot: o menu roda em câmera lenta
func _show_skill_tooltip(index: int) -> void:
	_hide_skill_tooltip()
	if index >= _skill_names.size():
		return
	var key := UIKeys.key_name(SKILL_ACTIONS[index])
	var body := "Custo: %d de Vínculo   ·   Tecla [%s]" % [roundi(_skill_costs[index]), key]
	if index < _skill_descriptions.size() and _skill_descriptions[index] != "":
		body = "%s\n\n%s" % [_skill_descriptions[index], body]
	_skill_tooltip = ItemTooltip.make(_skill_names[index], body)
	_skill_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_tooltip.top_level = true
	add_child(_skill_tooltip)
	_place_skill_tooltip.call_deferred(_skill_buttons[index])

func _place_skill_tooltip(button: Button) -> void:
	if not is_instance_valid(_skill_tooltip):
		return
	var size := _skill_tooltip.get_combined_minimum_size()
	var rect := button.get_global_rect()
	var pos := Vector2(rect.get_center().x - size.x / 2.0, rect.position.y - size.y - 10.0)
	var screen := get_viewport_rect().size
	pos.x = clampf(pos.x, 8.0, screen.x - size.x - 8.0)
	pos.y = maxf(pos.y, 8.0)
	_skill_tooltip.global_position = pos

func _hide_skill_tooltip() -> void:
	if is_instance_valid(_skill_tooltip):
		_skill_tooltip.queue_free()
	_skill_tooltip = null
