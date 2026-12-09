extends ItemCollidable
class_name ItemPickup

# Item no chão: o jogador pega com a tecla de interagir (F), com o popup "Pegar". Curas e
# power-ups temporários vão pra bolsa do Inventory (cheia: avisa e o item fica no chão);
# permanente vai pro Game.
# Com `random_items`, sorteia um deles ao nascer, com mais peso pra quem perdeu mais vida.

@export var item: ItemData
@export var random_items: Array[ItemData] = []
## Peso mínimo no sorteio, pra qualquer opção poder sair mesmo com a vida cheia
@export var base_weight := 0.1
## Som de pegar (E13)
@export var pickup_sfx: SoundFx = preload("res://resources/sfx/item_pickup.tres")
var _id: StringName # só item colocado na cena: coletado, não volta (drop não é salvo)
var _player: Node2D # jogador em cima do item (pode pegar)
var _prompt: InteractionPrompt

const PROMPT_SCENE := preload("res://scenes/ui/InteractionPrompt.tscn")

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
	body_exited.connect(_on_body_exited)
	_prompt = PROMPT_SCENE.instantiate() as InteractionPrompt
	_prompt.text = "Pegar %s" % item.display_name
	_prompt.position = Vector2(0, -32)
	add_child(_prompt)

# pisar não pega mais: só mostra o popup (ItemCollidable chamava interact aqui)
func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player = body
		_prompt.set_shown(true)

func _on_body_exited(body: Node2D) -> void:
	if body == _player:
		_player = null
		_prompt.set_shown(false)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or event.is_echo() or not is_instance_valid(_player):
		return
	get_viewport().set_input_as_handled()
	if _can_collect(_player):
		interact(_player)
	else:
		_prompt.flash_message(_refuse_message())

func _refuse_message() -> String:
	if item.type == ItemData.Type.PERMANENT:
		return "Já obtido"
	return "Inventário cheio (%d/%d)" % [item.stack_max, item.stack_max]

func _can_collect(body: Node) -> bool:
	var player := body as Character
	if item == null or player == null or not player.is_in_group("player") or player.health.health <= 0:
		return false
	if item.type == ItemData.Type.PERMANENT:
		return not item.id in Game.permanents_owned
	var inventory := _inventory(player)
	return inventory != null and inventory.can_take(item)

func interact(actor: Node) -> void:
	if not enabled or _interacted:
		return
	Audio.play_2d(pickup_sfx, global_position)
	if item.type == ItemData.Type.PERMANENT:
		Game.add_permanent(item.id)
		Events.progress_notice.emit("Power-up permanente: %s" % item.display_name)
	else:
		_inventory(actor).take(item) # curas e temporários: bolsa
		Events.progress_notice.emit("%s enviado para o inventário" % item.display_name)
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
