extends Chunk

@export var slime_scene: PackedScene

var _companion_spawn_pending := false

func _ready() -> void:
	var slime_spawn := get_node_or_null("SlimePosition1") as Marker2D
	if slime_spawn != null:
		var slime := slime_scene.instantiate() as Enemy
		# nasce por código mas é inimigo do mapa: derrotado, não volta
		slime.persist_id = StringName("%s:SlimePosition1" % scene_file_path)
		add_child(slime)
		slime.global_position = slime_spawn.global_position

	var companion_encounter := get_node_or_null("Puzzle_2/CompanionEncounter") as Area2D
	if companion_encounter != null:
		companion_encounter.body_entered.connect(_on_companion_encounter_body_entered)

	var puzzle_controller := get_node_or_null("Puzzle_2/Puzzle_2_controler") as PuzzleController
	if puzzle_controller == null:
		push_error("Chunk1 precisa de Puzzle_2/Puzzle_2_controler.")
	else:
		puzzle_controller.solved.connect(_on_puzzle_2_solved)

	var reward_chest := get_node_or_null("Chest") as Chest
	if reward_chest == null:
		push_error("Chunk1 precisa de um Chest para a recompensa do Puzzle 2.")
	else:
		reward_chest.collected.connect(_on_puzzle_2_chest_collected)

	super()

func _on_companion_encounter_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player") or Game.companion_met or _companion_spawn_pending:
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
	(get_node("Puzzle_2/CompanionEncounter") as Area2D).set_deferred("monitoring", false)
	_spawn_companion.call_deferred(scene_root, companion_spawn.global_position)

func _on_puzzle_2_solved() -> void:
	if Game.puzzle_2_completed:
		return
	Game.puzzle_2_completed = true

func _on_puzzle_2_chest_collected(actor: Node, reward_type: int, _reward_id: StringName, _amount: float) -> void:
	if reward_type != Chest.RewardType.WEAPON:
		return

	var weapon_manager := actor.get_node_or_null("WeaponManager") as WeaponManager
	if weapon_manager == null:
		push_error("Não foi possível desbloquear as armas: WeaponManager não encontrado no ator.")
		return
	weapon_manager.unlock_configured_weapons()
