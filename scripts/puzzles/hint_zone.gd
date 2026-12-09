extends Area2D
class_name HintZone

# Dicas do lobo (E11): com o jogador dentro da zona, fora de combate e sem progresso no puzzle por
# stuck_time segundos, o lobo fala a próxima dica numa caixa que não pausa o jogo
# (Events.dialogue_requested com um DialogueData passivo). Progresso = algum elemento do puzzle
# mudar de estado (zera o tempo); puzzle resolvido = a zona desliga.
# Nas dicas, {ação} vira a tecla dela (UIKeys), ex.: "role com {dodge}".

## Puzzle da zona. Vazio: a zona só conta o tempo (não desliga sozinha)
@export var puzzle: PuzzleController
## Outros nós que contam como progresso (toggled/activated), fora dos elementos do puzzle
## (ex.: a placa que baixa os espinhos)
@export var progress_nodes: Array[Node] = []
@export_multiline var hints: Array[String] = []
## Segundos parado na zona (sem progresso) até a 1ª dica
@export var stuck_time := 90.0
## Depois da 1ª, segundos entre uma dica e a próxima (repete a lista em ciclo)
@export var repeat_time := 60.0
## Quanto tempo cada fala fica na tela
@export var line_time := 5.0
@export var speaker := "Lobo"
## Sem CollisionShape2D filho: cria um círculo com esse raio
@export var radius := 0.0
## false: fala mesmo antes de conhecer o lobo (ex.: esgoto, que vem antes da cela). Aí quem fala é
## o pensamento do jogador: use speaker vazio
@export var needs_companion := true

var _timer := 0.0
var _next := 0
var _done := false
var _showing := false # a dica atual ainda está na tela (o tempo da próxima só conta depois)

func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_mask_value(2, true) # player
	monitorable = false
	if radius > 0.0 and get_children().filter(func(c): return c is CollisionShape2D).is_empty():
		var shape := CircleShape2D.new()
		shape.radius = radius
		var node := CollisionShape2D.new()
		node.shape = shape
		add_child(node)
	Events.dialogue_finished.connect(func(tag, _choice): if tag == &"hint": _showing = false)
	var watched: Array[Node] = progress_nodes.duplicate()
	if puzzle != null:
		puzzle.solved.connect(_finish)
		watched.append_array(puzzle.elements)
	for el in watched:
		if not is_instance_valid(el):
			continue
		if el.has_signal("toggled"):
			el.connect("toggled", func(_on): _timer = 0.0)
		elif el.has_signal("activated"):
			el.connect("activated", func(): _timer = 0.0)

func _physics_process(delta: float) -> void:
	if _done or hints.is_empty() or _showing:
		return
	if puzzle != null and (puzzle.is_solved or puzzle.is_completed):
		_finish()
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var wolf := get_tree().get_first_node_in_group("companion") as Companion
	if player == null or (wolf != null and wolf.in_combat()):
		return
	if needs_companion and (not Game.companion_met or wolf == null or wolf.health.health <= 0):
		return
	if not overlaps_body(player):
		return
	_timer += delta
	if _timer < (stuck_time if _next == 0 else repeat_time):
		return
	_timer = 0.0
	_showing = true
	say(hints[_next % hints.size()])
	_next += 1

## Mostra uma fala do lobo sem pausar (também serve pra quem quiser chamar direto)
func say(text: String) -> void:
	var data := DialogueData.new()
	data.speaker = speaker
	data.lines = [_with_keys(text)]
	data.question = ""
	data.pause_game = false
	data.auto_advance = line_time
	Events.dialogue_requested.emit(data, &"hint")

func _finish() -> void:
	_done = true
	set_physics_process(false)

static func _with_keys(text: String) -> String:
	var regex := RegEx.create_from_string("\\{(\\w+)\\}")
	var out := text
	for m in regex.search_all(text):
		out = out.replace(m.get_string(), UIKeys.key_name(StringName(m.get_string(1))))
	return out
