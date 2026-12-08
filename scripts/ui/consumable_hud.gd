extends Control
class_name ConsumableHUD

# Slot do item equipado na tecla de uso, ao lado da munição (GDD 12): ícone, nome com a
# quantidade na bolsa, a tecla de uso e a barrinha do tempo do efeito ativo.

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
		_inventory.use_failed.connect(_flash)
	_refresh()

# não deu pra usar (vida cheia): o nome vira o aviso por um instante
func _flash(message: String) -> void:
	_name.text = message
	_name.modulate = Color(0.95, 0.45, 0.38)
	await get_tree().create_timer(1.2).timeout
	_name.modulate = Color.WHITE
	_refresh()

func _refresh() -> void:
	var item: ItemData = _inventory.equipped if _inventory else null
	_icon.visible = item != null
	_name.text = "%s x%d" % [item.display_name, _inventory.count(item)] if item else ""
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
