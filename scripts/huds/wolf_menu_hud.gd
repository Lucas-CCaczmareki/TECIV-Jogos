extends Control
class_name WolfMenuHUD

# HUD do menu de comandos do lobo (GDD 11, TDD 12): relógio de Vínculo, botão "Encerrar",
# botões das skills e barra de Vínculo. Layout na cena WolfMenuHUD.tscn.
# O mundo escurece pelo CanvasModulate do World; a HUD de jogo, pelo HudManager.
# Não conhece o lobo: o HudManager liga tudo em bind() e repassa os botões por signal (TDD 04).

signal skill_pressed(index: int)
signal close_pressed

const SKILL_ACTIONS: Array[StringName] = [&"skill_1", &"skill_2", &"skill_3"]

@export var fade_time := 0.15

@onready var _content: Control = $Content
@onready var _clock: BondClock = $Content/ClockBox/BondClock
@onready var _close_button: Button = $Content/ClockBox/CloseButton
@onready var _bar: ProgressBar = $Content/Bottom/BondBar
@onready var _bar_label: Label = $Content/Bottom/BondBar/Value
@onready var _warning: Label = $Warning
@onready var _aim_hint: Label = $Content/AimHint
# um botão por tecla (1, 2, 3); os que não têm skill equipada ficam escondidos
@onready var _skill_buttons: Array[Button] = [
	$Content/Bottom/Skills/Skill1, $Content/Bottom/Skills/Skill2, $Content/Bottom/Skills/Skill3,
]

var _skill_costs: Array[float] = []
var _skill_names: Array[String] = []
var _tween: Tween
var _warning_tween: Tween

func _ready() -> void:
	# as teclas vêm do InputMap: mudar o atalho atualiza os textos
	_close_button.text = "Encerrar [%s]" % UIKeys.key_name(&"wolf_menu")
	_close_button.pressed.connect(func(): close_pressed.emit())
	for i in _skill_buttons.size():
		_skill_buttons[i].pressed.connect(func(): skill_pressed.emit(i))
		_skill_buttons[i].hide()

# ==============================================================================
# BIND (HudManager)
# ==============================================================================
## skills: [{"name": String, "cost": float}, ...] na ordem das teclas 1, 2, 3
func bind(stamina: StaminaComponent, skills: Array) -> void:
	_skill_costs.clear()
	_skill_names.clear()
	for i in _skill_buttons.size():
		var button := _skill_buttons[i]
		button.visible = i < skills.size()
		if not button.visible:
			continue
		var cost: float = skills[i]["cost"]
		button.text = "%s: %s" % [UIKeys.key_name(SKILL_ACTIONS[i]), skills[i]["name"]]
		button.tooltip_text = "Custo: %d de Vínculo" % roundi(cost)
		_skill_costs.append(cost)
		_skill_names.append(skills[i]["name"])

	if not stamina.stamina_changed.is_connected(_on_bond_changed):
		stamina.stamina_changed.connect(_on_bond_changed)
	_on_bond_changed(stamina.stamina, stamina.max_stamina) # já entrega o valor atual

func _on_bond_changed(current: float, maximum: float) -> void:
	_bar.max_value = maximum
	_bar.value = current
	_bar_label.text = "Vínculo  %d / %d" % [ceili(current), roundi(maximum)]
	_clock.ratio = current / maximum if maximum > 0.0 else 0.0
	# skill sem Vínculo suficiente fica apagada
	for i in _skill_costs.size():
		_skill_buttons[i].disabled = current < _skill_costs[i]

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
	_content.visible = false # some na hora: o jogador já voltou a controlar o personagem

# ==============================================================================
# MIRA (skills com alvo)
# ==============================================================================
func show_aim(index: int, _max_range: float) -> void:
	var skill_key := UIKeys.key_name(SKILL_ACTIONS[index])
	_aim_hint.text = "%s: escolha o alvo  ·  Confirmar [%s / %s]  ·  Cancelar [%s]" % [
		_skill_names[index] if index < _skill_names.size() else "Skill",
		UIKeys.key_name(&"fire"), skill_key, UIKeys.key_name(&"wolf_cancel"),
	]
	_aim_hint.visible = true
	for i in _skill_buttons.size():
		_skill_buttons[i].modulate = Color.WHITE if i == index else Color(1, 1, 1, 0.45)

func hide_aim() -> void:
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
