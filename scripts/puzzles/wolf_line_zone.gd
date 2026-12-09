extends Area2D
class_name WolfLineZone

# Fala do lobo que acontece uma vez quando o jogador e o lobo estão os dois dentro da zona
# (ex.: depois de passar pelos espinhos, ele avisa da fenda na grade). Usa a mesma caixa de fala
# das dicas (HintZone.say: não pausa). Falou uma vez, não repete na partida (Game.consumed_objects).
# Nas falas, {ação} vira a tecla dela (UIKeys).

@export_multiline var text := ""
@export var speaker := "Lobo"
## Quanto tempo a fala fica na tela
@export var line_time := 6.0
## Puzzle que, já resolvido, faz a fala não acontecer mais. Vazio: não confere
@export var puzzle: PuzzleController

var _id: StringName
var _done := false

func _ready() -> void:
	monitorable = false
	collision_layer = 0
	collision_mask = 0
	set_collision_mask_value(2, true) # player
	set_collision_mask_value(4, true) # companion
	_id = Game.persistent_id(self)
	_done = Game.is_consumed(_id)
	body_entered.connect(func(_body): _check())

func _check() -> void:
	if _done or text == "":
		return
	if puzzle != null and (puzzle.is_solved or puzzle.is_completed):
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var wolf := get_tree().get_first_node_in_group(&"companion") as Companion
	if player == null or wolf == null or wolf.health.health <= 0:
		return
	if not (overlaps_body(player) and overlaps_body(wolf)):
		return
	_done = true
	Events.object_consumed.emit(_id)
	var data := DialogueData.new()
	data.speaker = speaker
	data.lines = [HintZone._with_keys(text)]
	data.question = ""
	data.pause_game = false
	data.auto_advance = line_time
	Events.dialogue_requested.emit(data, &"hint")
