extends Control
class_name ConsumableHUD

# Slot do item ativo na tecla de uso, ao lado da munição (GDD 12): ícone, nome com a
# quantidade na bolsa, a tecla de uso e a barrinha do tempo do efeito ativo. Ao lado, uma coluna
# com os Inventory.SLOT_COUNT itens equipados (o ativo com borda dourada; segurar o E troca).

@onready var _icon: Control = $Frame/Icone
@onready var _flask: FlaskIcon = $Frame/Icone/Frasco
@onready var _name: Label = $Nome
@onready var _key_holder: Control = $Tecla
@onready var _bar_background: ColorRect = $Barra
@onready var _bar: ColorRect = $Barra/Preenchimento
@onready var _effect_name: Label = $Efeito

var _inventory: Inventory
var _pips: Array[Panel] = []

const PIP_SIZE := 14.0
const PIP_GAP := 3.0

func _ready() -> void:
	_key_holder.add_child(UIKeys.make_keycap(UIKeys.key_name(&"use_consumable")))
	# coluna dos slots equipados, colada à esquerda do quadro do item
	for i in Inventory.SLOT_COUNT:
		var pip := Panel.new()
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		pip.offset_left = $Frame.offset_left - PIP_SIZE - 6.0
		pip.offset_right = pip.offset_left + PIP_SIZE
		pip.offset_top = $Frame.offset_top + i * (PIP_SIZE + PIP_GAP)
		pip.offset_bottom = pip.offset_top + PIP_SIZE
		pip.add_theme_stylebox_override("panel", StyleBoxFlat.new())
		add_child(pip)
		_pips.append(pip)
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
		_flask.color = item.color
	for i in _pips.size():
		var slot_item: ItemData = _inventory.slots[i] if _inventory and i < _inventory.slots.size() else null
		var style := _pips[i].get_theme_stylebox("panel") as StyleBoxFlat
		style.bg_color = slot_item.color if slot_item else Color(0.05, 0.04, 0.04, 0.7)
		var active := _inventory != null and i == _inventory.active_slot and slot_item != null
		style.border_color = Color(0.95, 0.82, 0.45) if active else Color(0.5, 0.47, 0.42)
		style.set_border_width_all(2 if active else 1)
		style.set_corner_radius_all(2)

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
