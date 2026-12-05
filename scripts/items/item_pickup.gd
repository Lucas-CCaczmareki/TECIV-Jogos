extends ItemCollidable
class_name ItemPickup

# Item no chão: o jogador coleta ao pisar. Cura aplica na hora; power-up temporário vai pro slot
# do Inventory (slot cheio: o item fica no chão); permanente vai pro Game.
# Com `random_items`, sorteia um deles ao nascer, com mais peso pra quem perdeu mais vida.

@export var item: ItemData
@export var random_items: Array[ItemData] = []
## Peso mínimo no sorteio, pra qualquer opção poder sair mesmo com a vida cheia
@export var base_weight := 0.1

var _id: StringName # só item colocado na cena: coletado, não volta (drop não é salvo)

@onready var _icon: Polygon2D = $Icone
@onready var _outline: Polygon2D = $Contorno

func _ready() -> void:
	super()
	if owner != null:
		_id = Game.persistent_id(self)
		if Game.is_consumed(_id):
			queue_free()
			return
	if not random_items.is_empty():
		item = _pick()
	if item == null:
		push_error("ItemPickup '%s' sem item." % name)
		queue_free()
		return
	effect_id = item.id
	_icon.color = item.color
	if item.type == ItemData.Type.CONSUMABLE:
		_outline.color = Color.WHITE # contorno claro: diferente das curas

func _can_collect(body: Node) -> bool:
	var player := body as Character
	if item == null or player == null or not player.is_in_group("player") or player.health.health <= 0:
		return false
	if item.type == ItemData.Type.PERMANENT:
		return not item.id in Game.permanents_owned
	if item.type == ItemData.Type.CONSUMABLE:
		var inventory := _inventory(player)
		return inventory != null and inventory.has_free_slot()
	return item.can_apply(player, _companion())

func interact(actor: Node) -> void:
	if not enabled or _interacted:
		return
	match item.type:
		ItemData.Type.CONSUMABLE:
			_inventory(actor).take(item)
		ItemData.Type.PERMANENT:
			Game.add_permanent(item.id)
		_:
			item.apply(actor as Character, _companion())
	Events.progress_notice.emit(item.display_name)
	if _id != &"":
		Events.object_consumed.emit(_id)
	super(actor)

func _inventory(actor: Node) -> Inventory:
	return actor.get_node_or_null("Inventory") as Inventory

func _companion() -> Character:
	return get_tree().get_first_node_in_group("companion") as Character

func _pick() -> ItemData:
	var player := get_tree().get_first_node_in_group("player") as Character
	var companion := _companion()
	var options: Array[ItemData] = []
	var weights: Array[float] = []
	var total := 0.0
	for option in random_items:
		if companion == null and option.type == ItemData.Type.HEAL and option.heal_player <= 0.0:
			continue # sem o lobo, cura só dele não serve
		var weight := base_weight + option.heal_player * ItemData.missing(player) \
			+ option.heal_companion * ItemData.missing(companion)
		options.append(option)
		weights.append(weight)
		total += weight
	var roll := randf() * total
	for i in options.size():
		roll -= weights[i]
		if roll < 0.0:
			return options[i]
	return options.back() if not options.is_empty() else null
