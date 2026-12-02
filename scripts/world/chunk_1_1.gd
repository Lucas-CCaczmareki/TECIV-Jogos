extends Node2D

@export var slime_scene: PackedScene
@export var companion_scene: PackedScene
@export var nav_agent_radius_px: float = 12.0 # folga das paredes, em pixels do mundo

var _companion_spawn_pending := false

func _ready() -> void:
	var slime_spawn := get_node_or_null("SlimePosition1") as Marker2D
	if slime_spawn != null:
		var slime := slime_scene.instantiate() as Node2D
		add_child(slime)
		slime.global_position = slime_spawn.global_position

	var companion_encounter := get_node_or_null("Puzzle_2/CompanionEncounter") as Area2D
	if companion_encounter != null:
		companion_encounter.body_entered.connect(_on_companion_encounter_body_entered)

	var puzzle_controller := get_node_or_null("Puzzle_2/Puzzle_2_controler") as PuzzleController
	if puzzle_controller == null:
		push_error("Chunk_1_1 precisa de Puzzle_2/Puzzle_2_controler.")
	else:
		puzzle_controller.solved.connect(_on_puzzle_2_solved)

	var reward_chest := get_node_or_null("Chest") as Chest
	if reward_chest == null:
		push_error("Chunk_1_1 precisa de um Chest para a recompensa do Puzzle 2.")
	else:
		reward_chest.collected.connect(_on_puzzle_2_chest_collected)

	_setup_navigation()

func _on_companion_encounter_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player") or Game.companion_met or _companion_spawn_pending:
		return
	if companion_scene == null:
		push_error("Chunk_1_1 não tem uma cena configurada para o Companion.")
		return

	var companion_spawn := get_node_or_null("Puzzle_2/CompanionSpawnPoint") as Marker2D
	if companion_spawn == null:
		push_error("Chunk_1_1 precisa de Puzzle_2/CompanionSpawnPoint.")
		return

	var scene_root := get_tree().current_scene
	if scene_root == null:
		push_error("Chunk_1_1 não encontrou a cena principal para adicionar o Companion.")
		return

	_companion_spawn_pending = true
	(get_node("Puzzle_2/CompanionEncounter") as Area2D).set_deferred("monitoring", false)
	_spawn_companion.call_deferred(scene_root, companion_spawn.global_position)

func _spawn_companion(scene_root: Node, spawn_position: Vector2) -> void:
	var companion := companion_scene.instantiate() as Node2D
	scene_root.add_child(companion)
	companion.global_position = spawn_position
	Game.companion_met = true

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

func _setup_navigation() -> void:
	var ground: TileMapLayer = $Ground
	var walls: TileMapLayer = $Walls

	var region := NavigationRegion2D.new()
	add_child(region)

	# chão = área andável; paredes = obstáculo. A união/diferença é feita no bake
	var data := NavigationMeshSourceGeometryData2D.new()
	for outline in _layer_outlines(ground, region):
		data.add_traversable_outline(outline)
	for outline in _layer_outlines(walls, region):
		data.add_obstruction_outline(outline)

	var poly := NavigationPolygon.new()
	poly.agent_radius = nav_agent_radius_px / global_scale.x # a chunk tem escala 5
	NavigationServer2D.bake_from_source_geometry_data(poly, data)
	region.navigation_polygon = poly

# agrupa as células de uma TileMapLayer em "corridas" horizontais (1 retângulo por corrida)
# e devolve os contornos no espaço local da region
func _layer_outlines(layer: TileMapLayer, region: Node2D) -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	var rows := {}
	for cell in layer.get_used_cells():
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)

	for y in rows:
		var xs: Array = rows[y]
		xs.sort()
		var start: int = xs[0]
		var prev: int = xs[0]
		for i in range(1, xs.size() + 1):
			if i == xs.size() or xs[i] != prev + 1:
				outlines.append(_run_outline(layer, region, start, prev, y))
				if i < xs.size():
					start = xs[i]
			if i < xs.size():
				prev = xs[i]
	return outlines

func _run_outline(layer: TileMapLayer, region: Node2D, x0: int, x1: int, y: int) -> PackedVector2Array:
	var ts := Vector2(layer.tile_set.tile_size)
	var tl := layer.map_to_local(Vector2i(x0, y)) - ts / 2.0
	var br := layer.map_to_local(Vector2i(x1, y)) + ts / 2.0
	var pts := PackedVector2Array([tl, Vector2(br.x, tl.y), br, Vector2(tl.x, br.y)])
	for i in pts.size():
		pts[i] = region.to_local(layer.to_global(pts[i])) # tile -> mundo -> region
	return pts
