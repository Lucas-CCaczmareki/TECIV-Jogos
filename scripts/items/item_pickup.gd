extends ItemCollidable
class_name ItemPickup

# Item no chão: o jogador coleta ao pisar.
# Com `random_items`, sorteia um deles ao nascer, com mais peso pra quem perdeu mais vida.

@export var item: ItemData
@export var random_items: Array[ItemData] = []
## Peso mínimo no sorteio, pra qualquer opção poder sair mesmo com a vida cheia
@export var base_weight := 0.1

@onready var _icon: Polygon2D = $Icone

func _ready() -> void:
	super()
	if not random_items.is_empty():
		item = _pick()
	if item == null:
		push_error("ItemPickup '%s' sem item." % name)
		queue_free()
		return
	effect_id = item.id
	_icon.color = item.color

func _can_collect(body: Node) -> bool:
	var player := body as Character
	return item != null and player != null and player.is_in_group("player") \
		and player.health.health > 0 and item.can_apply(player, _companion())

func interact(actor: Node) -> void:
	if not enabled or _interacted:
		return
	item.apply(actor as Character, _companion())
	Events.progress_notice.emit(item.display_name)
	super(actor)

func _companion() -> Character:
	return get_tree().get_first_node_in_group("companion") as Character

func _pick() -> ItemData:
	var player := get_tree().get_first_node_in_group("player") as Character
	var companion := _companion()
	var options: Array[ItemData] = []
	var weights: Array[float] = []
	var total := 0.0
	for option in random_items:
		if companion == null and option.heal_player <= 0.0:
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
