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

func _ready() -> void:
	portrait.texture = portrait_texture
	portrait.accent_color = accent_color
	portrait.queue_redraw()

	# cada painel tem sua cor de stamina
	var fill := stamina_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	fill.bg_color = stamina_color
	fill.border_color = stamina_color.lightened(0.25)
	stamina_bar.add_theme_stylebox_override("fill", fill)

func bind(health: HealthComponent, stamina: StaminaComponent) -> void:
	health.health_changed.connect(_on_health_changed)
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

func _on_stamina_changed(current: float, maximum: float) -> void:
	stamina_bar.max_value = maximum
	stamina_bar.value = current
	stamina_label.text = "%d/%d" % [ceili(current), roundi(maximum)]
