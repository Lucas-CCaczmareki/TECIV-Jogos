extends Node2D

@export var slime_scene: PackedScene
@export var companion_scene: PackedScene
# folga das paredes, em pixels do mundo. Precisa ser menor que metade do corredor mais estreito
# (1 tile = 80 px), senão a malha some ali e ninguém passa (ex: portas)
@export var nav_agent_radius_px: float = 32.0 # >= raio dos pés do maior inimigo (slime ~33 px)

var _companion_spawn_pending := false

func _ready() -> void:
	var slime_spawn := get_node_or_null("SlimePosition1") as Marker2D
	if slime_spawn != null:
		var slime := slime_scene.instantiate() as Node2D
		add_child(slime)
		slime.global_position = slime_spawn.global_position

	# respawn depois de já ter encontrado o lobo: ele volta junto do jogador
	if Game.companion_met and companion_scene != null:
		var player_spawn := get_node_or_null("PlayerSpawnPoint") as Marker2D
		if player_spawn != null:
			_spawn_companion.call_deferred(_world_root(), player_spawn.global_position + Vector2(80, 0))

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

	var scene_root := _world_root()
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

# Player e Companion são filhos do World (TDD 02), não da cena atual (que pode ser o Main)
func _world_root() -> Node:
	var player := get_tree().get_first_node_in_group("player")
	return player.get_parent() if player else get_tree().current_scene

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

var _nav_region: NavigationRegion2D
var _rebake_pending := false

func _setup_navigation() -> void:
	_nav_region = NavigationRegion2D.new()
	add_child(_nav_region)

	# portas e bloqueios mudam durante o jogo: a malha é refeita quando mudam
	for door in find_children("*", "Door", true, false):
		door.opened.connect(_queue_rebake)
		door.closed.connect(_queue_rebake)
	for room in find_children("*", "Room", true, false):
		room.started.connect(_queue_rebake)
		room.cleared.connect(_queue_rebake)
	for plate in find_children("*", "PressurePlate", true, false):
		plate.toggled.connect(_queue_rebake.unbind(1)) # espinhos sobem/descem

	var poly := _new_nav_polygon()
	NavigationServer2D.bake_from_source_geometry_data(poly, _nav_source_geometry())
	_nav_region.navigation_polygon = poly

func _new_nav_polygon() -> NavigationPolygon:
	var poly := NavigationPolygon.new()
	poly.agent_radius = nav_agent_radius_px / global_scale.x # a chunk tem escala 5
	return poly

func _nav_source_geometry() -> NavigationMeshSourceGeometryData2D:
	var ground: TileMapLayer = $Ground
	var walls: TileMapLayer = $Walls

	# chão = área andável; paredes = obstáculo. A união/diferença é feita no bake
	var data := NavigationMeshSourceGeometryData2D.new()
	for outline in _layer_outlines(ground, _nav_region):
		data.add_traversable_outline(outline)
	for outline in _layer_outlines(walls, _nav_region):
		data.add_obstruction_outline(outline)
	# o resto do cenário que bloqueia (portas fechadas, bloqueios de sala, espinhos, baús...).
	# Sem isso o inimigo traçava a rota através de uma porta fechada e ficava empurrando ela
	for outline in _static_obstacle_outlines():
		data.add_obstruction_outline(outline)
	return data

# vários avisos no mesmo frame viram um bake só. Espera a física aplicar os set_deferred
# (collision_layer/disabled) antes de ler o cenário, e faz o bake fora da thread principal
func _queue_rebake() -> void:
	if _rebake_pending:
		return
	_rebake_pending = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rebake_pending = false
	var poly := _new_nav_polygon()
	NavigationServer2D.bake_from_source_geometry_data_async(poly, _nav_source_geometry(), func():
		if is_instance_valid(_nav_region):
			_nav_region.navigation_polygon = poly)

func _static_obstacle_outlines() -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	var doors := find_children("*", "Door", true, false)
	for node in find_children("*", "StaticBody2D", true, false):
		var body := node as StaticBody2D
		if body.name == "WallsCollision" or body is AnimatableBody2D: # paredes já vêm dos tiles; plataforma se move
			continue
		var door := _door_of(body, doors)
		if door != null and body == door.blocking_body:
			if door.is_open:
				continue # a porta usa set_deferred: confia no estado dela, não na layer
		elif body.collision_layer & 1 == 0:
			continue
		for child in body.get_children():
			var shape_node := child as CollisionShape2D
			if shape_node == null or shape_node.disabled or shape_node.shape == null:
				continue
			var rect := shape_node.shape.get_rect()
			var xf := shape_node.global_transform
			var outline := PackedVector2Array()
			for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
				outline.append(_nav_region.to_local(xf * corner))
			outlines.append(outline)
	return outlines

func _door_of(body: Node, doors: Array[Node]) -> Door:
	for door in doors:
		if door.is_ancestor_of(body):
			return door as Door
	return null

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
