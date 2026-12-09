extends Chunk

@export var slime_scene: PackedScene
## Efeito ao pegar a chave do esgoto
@export var key_fx: PackedScene
## Efeito do cadeado abrindo na porta da cela
@export var unlock_fx: PackedScene

var _companion_spawn_pending := false
var _key: PuzzleKey
var _key_controller: PuzzleController
var _carrying_key := false # pegou a chave e ainda não voltou com ela

# o lobo começa dormindo na cela (sala de cima: Puzzle_2/CellGate + SleepingWolf). A chave do esgoto
# (Puzzle_1/PuzzleKey) é a chave da cela; a porta do esgoto não é mais trancada
@onready var _cell_gate := get_node_or_null("Puzzle_2/CellGate") as Door
@onready var _sleeping_wolf := get_node_or_null("Puzzle_2/SleepingWolf") as SleepingWolf

func _ready() -> void:
	var slime_spawn := get_node_or_null("SlimePosition1") as Marker2D
	if slime_spawn != null:
		var slime := slime_scene.instantiate() as Enemy
		# nasce por código mas é inimigo do mapa: derrotado, não volta
		slime.persist_id = StringName("%s:SlimePosition1" % scene_file_path)
		add_child(slime)
		slime.global_position = slime_spawn.global_position

	if _cell_gate:
		_cell_gate.monitoring = false # só abre por código: sem "Abrir"/"trancada" brigando com o "Conversar" do lobo

	if Game.companion_met:
		# já se aliou: cela aberta e sem o lobo dormindo (o Companion volta pela Chunk)
		if _sleeping_wolf:
			_sleeping_wolf.queue_free()
		_open_cell(false)
	elif _sleeping_wolf:
		_sleeping_wolf.joined.connect(_on_wolf_joined)

	# a chave só vale quando o jogador volta com ela pro lado de partida (Puzzle_1/ChegadaChave):
	# cair no esgoto no caminho reseta o puzzle e a chave volta pro lugar
	_key = get_node_or_null("Puzzle_1/PuzzleKey") as PuzzleKey
	_key_controller = get_node_or_null("Puzzle_1/Puzzle_1_controler") as PuzzleController
	if _key != null:
		_key.collected.connect(_on_cell_key_collected)
	var arrival := get_node_or_null("Puzzle_1/ChegadaChave") as Area2D
	if arrival != null:
		arrival.body_entered.connect(_on_key_arrival)
	var hazard := get_node_or_null("Puzzle_1/SewerHazard") as SewerHazard
	if hazard != null:
		hazard.player_fell.connect(_on_player_fell_sewer)

	var puzzle_controller := get_node_or_null("Puzzle_2/Puzzle_2_controler") as PuzzleController
	if puzzle_controller == null:
		push_error("Chunk1 precisa de Puzzle_2/Puzzle_2_controler.")
	else:
		puzzle_controller.solved.connect(_on_puzzle_2_solved)

	super()

## Abre a porta da cela (o lobo se aliou ou já tinha se aliado)
func _open_cell(animate := true) -> void:
	if _cell_gate == null:
		return
	_cell_gate.unlock()
	if animate:
		_cell_gate.open()
		if unlock_fx:
			SheetAnimation.spawn_once(unlock_fx, self, _cell_gate.global_position + Vector2(0, -90))
	else:
		_cell_gate.start_open = true
		_cell_gate._apply_state(true, false)

func _on_cell_key_collected(_actor: Node) -> void:
	if Game.has_cell_key:
		return
	_carrying_key = true
	if key_fx and _key:
		SheetAnimation.spawn_once(key_fx, self, _key.global_position)
	Events.progress_notice.emit("Chave da cela: volte com ela")

# voltou pro lado de partida com a chave: agora vale (conclui o puzzle e salva)
func _on_key_arrival(body: Node2D) -> void:
	if not _carrying_key or not body.is_in_group("player"):
		return
	_carrying_key = false
	Game.has_cell_key = true
	if _key_controller:
		_key_controller.complete()
	Events.progress_notice.emit("Chave da cela")

# o controller reseta o puzzle sozinho (a chave volta pro lugar); aqui só o aviso
func _on_player_fell_sewer(_body: Node2D) -> void:
	if _carrying_key:
		_carrying_key = false
		Events.progress_notice.emit("A chave caiu no esgoto")

# SIM na conversa, com a chave: abre a cela e o lobo de verdade nasce onde dormia
func _on_wolf_joined(at: Vector2) -> void:
	if Game.companion_met or _companion_spawn_pending:
		return
	if companion_scene == null:
		push_error("Chunk1 não tem uma cena configurada para o Companion.")
		return

	var companion_spawn := get_node_or_null("Puzzle_2/CompanionSpawnPoint") as Marker2D
	if companion_spawn == null:
		push_error("Chunk1 precisa de Puzzle_2/CompanionSpawnPoint.")
		return

	var scene_root := _world_root()
	if scene_root == null:
		push_error("Chunk1 não encontrou a cena principal para adicionar o Companion.")
		return

	_companion_spawn_pending = true
	_open_cell()
	if is_instance_valid(_sleeping_wolf):
		_sleeping_wolf.queue_free()
	_spawn_companion.call_deferred(scene_root, at if at != Vector2.INF else companion_spawn.global_position)
	# dica dos comandos do lobo, depois que ele aparece (o timer para nas conversas)
	get_tree().create_timer(2.0, false).timeout.connect(func(): Events.tutorial_requested.emit(&"wolf"))

func _on_puzzle_2_solved() -> void:
	if Game.puzzle_2_completed:
		return
	Game.puzzle_2_completed = true
