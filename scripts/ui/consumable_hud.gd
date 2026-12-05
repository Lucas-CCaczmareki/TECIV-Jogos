extends Control
class_name ConsumableHUD

# Slot do power-up temporário, ao lado da munição (GDD 12): ícone do item guardado,
# a tecla de uso e a barrinha do tempo do efeito ativo.

@onready var _icon: Control = $Frame/Icone
@onready var _name: Label = $Nome
@onready var _key_holder: Control = $Tecla
@onready var _bar_background: ColorRect = $Barra
@onready var _bar: ColorRect = $Barra/Preenchimento
@onready var _effect_name: Label = $Efeito

var _inventory: Inventory

func _ready() -> void:
	_key_holder.add_child(UIKeys.make_keycap(UIKeys.key_name(&"use_consumable")))
	_refresh()

func bind(inventory: Inventory) -> void:
	_inventory = inventory
	if _inventory != null:
		_inventory.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var item: ItemData = _inventory.consumable if _inventory else null
	_icon.visible = item != null
	_name.text = item.display_name if item else ""
	if item:
		_icon.modulate = item.color

	var effect: ItemData = _inventory.active_effect() if _inventory else null
	_bar_background.visible = effect != null
	_effect_name.visible = effect != null
	set_process(effect != null)
	if effect:
		_effect_name.text = effect.display_name
		_bar.color = effect.color
		_update_bar(effect)

func _process(_delta: float) -> void:
	var effect := _inventory.active_effect()
	if effect:
		_update_bar(effect)

func _update_bar(effect: ItemData) -> void:
	_bar.anchor_right = clampf(_inventory.remaining(effect) / effect.duration, 0.0, 1.0)
