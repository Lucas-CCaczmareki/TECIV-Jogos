
extends CanvasLayer
class_name PlayerHUD

@onready var health_bar: ProgressBar = $MarginContainer/VBoxContainer/HealthBar
@onready var health_label: Label = $MarginContainer/VBoxContainer/HealthLabel
@onready var stamina_bar: ProgressBar = $MarginContainer/VBoxContainer/StaminaBar
@onready var stamina_label: Label = $MarginContainer/VBoxContainer/StaminaLabel

var health_component: HealthComponent
var stamina_component: StaminaComponent

func _ready() -> void:
	# Busca os componentes do Player
	var player := get_parent() as Character
	health_component = player.get_node("HealthComponent") as HealthComponent
	stamina_component = player.get_node("StaminaComponent") as StaminaComponent

	# Os componentes avisam quando seus valores mudam
	health_component.health_changed.connect(_on_health_changed)
	stamina_component.stamina_changed.connect(_on_stamina_changed)

	# Inicializa a HUD com os valores atuais
	_on_health_changed(health_component.health, health_component.max_health)
	_sync_stamina.call_deferred()


func _sync_stamina() -> void:
	# Garante que o StaminaComponent já inicializou sua stamina
	_on_stamina_changed(stamina_component.stamina, stamina_component.max_stamina)


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = str(current) + " / " + str(maximum)


func _on_stamina_changed(current: float, maximum: float) -> void:
	stamina_bar.max_value = maximum
	stamina_bar.value = current
	stamina_label.text = str(ceili(current)) + " / " + str(roundi(maximum))
