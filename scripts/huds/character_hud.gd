extends Control
class_name CharacterHUD

# Painel de um personagem: retrato, vida e stamina (no lobo, o Vínculo).
# Não conhece o dono: o HudManager liga os componentes por bind() (TDD 04 e 12)

@export var portrait_texture: Texture2D
@export var stamina_color := Color(0.25, 0.47, 0.22)
@export var accent_color := Color(0.95, 0.82, 0.45)

@onready var portrait: Portrait = $Portrait
@onready var health_bar: ProgressBar = $HealthBar
@onready var stamina_bar: ProgressBar = $StaminaBar
@onready var health_label: Label = $HealthBar/Value
@onready var stamina_label: Label = $StaminaBar/Value
var _shield_bar: ProgressBar # escudo (Proteger) por cima da vida; some quando zera

func _ready() -> void:
	portrait.texture = portrait_texture
	portrait.accent_color = accent_color
	portrait.queue_redraw()

	# cada painel tem sua cor de stamina
	var fill := stamina_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	fill.bg_color = stamina_color
	fill.border_color = stamina_color.lightened(0.25)
	stamina_bar.add_theme_stylebox_override("fill", fill)
	_create_shield_bar()

# barra ciana translúcida sobre a de vida, do mesmo tamanho (criada por código: não mexe no layout)
func _create_shield_bar() -> void:
	_shield_bar = ProgressBar.new()
	_shield_bar.name = "ShieldBar"
	_shield_bar.show_percentage = false
	_shield_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shield_fill := StyleBoxFlat.new()
	shield_fill.bg_color = Color(0.5, 0.93, 1.0, 0.55)
	shield_fill.border_color = Color(0.8, 1.0, 1.0, 0.9)
	shield_fill.border_width_top = 2
	_shield_bar.add_theme_stylebox_override("fill", shield_fill)
	_shield_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_shield_bar.visible = false
	health_bar.add_child(_shield_bar)
	health_bar.move_child(_shield_bar, 0) # atrás do texto de valor

func bind(health: HealthComponent, stamina: StaminaComponent) -> void:
	health.health_changed.connect(_on_health_changed)
	health.shield_changed.connect(_on_shield_changed.bind(health))
	stamina.stamina_changed.connect(_on_stamina_changed)
	# já entrega o valor atual
	_on_health_changed(health.health, health.max_health)
	_on_stamina_changed(stamina.stamina, stamina.max_stamina)

func set_show_numbers(value: bool) -> void:
	health_label.visible = value
	stamina_label.visible = value

func start_cooldown(duration: float) -> void:
	portrait.start_cooldown(duration)

func stop_cooldown() -> void:
	portrait.stop_cooldown()

func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "%d/%d" % [current, maximum]

func _on_shield_changed(current: int, health: HealthComponent) -> void:
	_shield_bar.max_value = health.max_health
	_shield_bar.value = current
	_shield_bar.visible = current > 0

func _on_stamina_changed(current: float, maximum: float) -> void:
	stamina_bar.max_value = maximum
	stamina_bar.value = current
	stamina_label.text = "%d/%d" % [ceili(current), roundi(maximum)]
