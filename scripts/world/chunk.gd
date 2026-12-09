extends Node2D
class_name Chunk

# Base de toda chunk (TDD 11, "Contrato de uma Chunk"). Estrutura esperada:
#   - PlayerSpawnPoint (Marker2D): onde o jogador entra e renasce
#   - Ground e Walls (TileMapLayer): usados pra montar a malha de navegação
#   - ChunkExit (opcional): gatilho pra próxima chunk

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var chunk_id := 0
@export var companion_scene: PackedScene
# folga das paredes, em pixels do mundo. Precisa ser menor que metade do corredor mais estreito
# (1 tile = 80 px), senão a malha some ali e ninguém passa (ex: portas)
## Música e som ambiente da chunk (E13). Vazio: mantém o que estiver tocando
@export var music: AudioStream
@export var ambience: AudioStream
## Música enquanto uma Room está em combate (volta pra music quando ela é limpa). Vazio: não troca.
## Uma Room com music_override (sala do chefe) toca a dela no lugar
@export var combat_music: AudioStream
@export var nav_agent_radius_px: float = 32.0 # >= raio dos pés do maior inimigo (slime ~33 px)
@export_group("Iluminação")
## Luz geral fora do alcance das luzes (branco = sem escurecer). Calabouço: penumbra azulada.
## Um trecho com luz diferente usa uma AmbientZone
@export var ambient_color := Color.WHITE
## Luz criada em cada tile de fogo (tochas e fogueiras pintadas no tileset). Vazio: nenhuma
@export var fire_tile_light: PackedScene
## Camada e source (atlas) dos tiles de fogo
@export var fire_tile_layer := "Objects"
@export var fire_tile_source := 4
@export_group("")

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	_add_fire_tile_lights()
	if music:
		Audio.play_music(music)
	if ambience:
		Audio.play_ambience(ambience)
	_connect_room_music(self)
	# respawn depois de já ter encontrado o lobo: ele volta junto do jogador.
	# Na troca de chunk ele já existe (é filho do World), então não nasce outro
	if Game.companion_met and companion_scene != null and get_tree().get_first_node_in_group("companion") == null:
		# ao lado do jogador, que pode ter renascido longe do PlayerSpawnPoint (checkpoint)
		var player := get_tree().get_first_node_in_group("player") as Node2D
		if player != null:
			_spawn_companion.call_deferred(_world_root(), player.global_position + Vector2(80, 0))

	_setup_navigation()

func _spawn_companion(scene_root: Node, spawn_position: Vector2) -> void:
	var companion := companion_scene.instantiate() as Node2D
	scene_root.add_child(companion)
	companion.global_position = spawn_position
	Game.companion_met = true

# Player e Companion são filhos do World (TDD 02), não da cena atual (que pode ser o Main)
func _world_root() -> Node:
	var player := get_tree().get_first_node_in_group("player")
	return player.get_parent() if player else get_tree().current_scene

# ==============================================================================
# NAVEGAÇÃO (malha feita em tempo de execução)
# ==============================================================================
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
	for spikes in find_children("*", "TimedSpikes", true, false):
		spikes.layout_changed.connect(_queue_rebake)

	var poly := _new_nav_polygon()
	NavigationServer2D.bake_from_source_geometry_data(poly, _nav_source_geometry())
	_nav_region.navigation_polygon = poly

	# salas e puzzles já concluídos abrem as passagens de forma deferida: refaz depois disso
	_queue_rebake()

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
	# células de parede sem colisão (ilhas, portões da Chunk2) não bloqueiam a malha: quem
	# bloqueia ali é a água (nav_obstacle) ou a porta fechada
	var skip := func(cell: Vector2i) -> bool: return walls.has_method("is_hole") and walls.is_hole(cell)
	for outline in _layer_outlines(walls, _nav_region, skip):
		data.add_obstruction_outline(outline)
	# o resto do cenário que bloqueia (portas fechadas, bloqueios de sala, espinhos, baús...).
	# Sem isso o inimigo traçava a rota através de uma porta fechada e ficava empurrando ela
	for outline in _static_obstacle_outlines():
		data.add_obstruction_outline(outline)
	# áreas que a IA não pisa (ex: canal de esgoto): grupo "nav_obstacle", shapes retangulares
	for outline in _area_obstacle_outlines():
		data.add_obstruction_outline(outline)
	return data

func _area_obstacle_outlines() -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	for area in get_tree().get_nodes_in_group("nav_obstacle"):
		if not is_ancestor_of(area):
			continue
		for child in area.get_children():
			var shape_node := child as CollisionShape2D
			if shape_node == null or shape_node.disabled or not shape_node.shape is RectangleShape2D:
				continue
			outlines.append(_rect_outline(shape_node))
	return outlines

func _rect_outline(shape_node: CollisionShape2D) -> PackedVector2Array:
	var rect := shape_node.shape.get_rect()
	var xf := shape_node.global_transform
	var outline := PackedVector2Array()
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		outline.append(_nav_region.to_local(xf * corner))
	return outline

# vários avisos no mesmo frame viram um bake só. Espera a física aplicar os set_deferred
# (collision_layer/disabled) antes de ler o cenário, e faz o bake fora da thread principal
func _queue_rebake() -> void:
	if _rebake_pending:
		return
	_rebake_pending = true
	var tree := get_tree()
	await tree.physics_frame
	await tree.physics_frame
	_rebake_pending = false
	if not is_inside_tree(): # a chunk saiu enquanto esperava (troca de mapa ou respawn)
		return
	var poly := _new_nav_polygon()
	NavigationServer2D.bake_from_source_geometry_data_async(poly, _nav_source_geometry(), func():
		if is_instance_valid(_nav_region):
			_nav_region.navigation_polygon = poly)

# ==============================================================================
# CONTORNOS (paredes, portas e obstáculos)
# ==============================================================================
func _static_obstacle_outlines() -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	var doors := find_children("*", "Door", true, false)
	for node in find_children("*", "StaticBody2D", true, false):
		var body := node as StaticBody2D
		if body.name == "WallsCollision" or body is AnimatableBody2D or body.is_in_group("player_barriers"): # paredes já vêm dos tiles; plataforma se move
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
func _layer_outlines(layer: TileMapLayer, region: Node2D, skip := Callable()) -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	var rows := {}
	for cell in layer.get_used_cells():
		if skip.is_valid() and skip.call(cell):
			continue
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

# ==============================================================================
# LUZ DOS TILES DE FOGO
# ==============================================================================
# um fogo pintado ocupa várias células: uma luz por grupo (células a até 2 de distância)
func _add_fire_tile_lights() -> void:
	if fire_tile_light == null:
		return
	var layer := get_node_or_null(fire_tile_layer) as TileMapLayer
	if layer == null:
		return
	var placed: Array[Vector2i] = []
	for cell in layer.get_used_cells_by_id(fire_tile_source):
		if placed.any(func(p: Vector2i) -> bool: return absi(p.x - cell.x) <= 2 and absi(p.y - cell.y) <= 2):
			continue
		placed.append(cell)
		var light := fire_tile_light.instantiate() as Node2D
		light.name = "LuzFogo%d" % placed.size()
		layer.add_child(light)
		light.position = layer.map_to_local(cell)

# ==============================================================================
# MÚSICA DE COMBATE
# ==============================================================================
# as Rooms avisam pra cima (started/cleared) e a chunk troca a música
func _connect_room_music(node: Node) -> void:
	for child in node.get_children():
		if child is Room:
			var room := child as Room
			room.started.connect(_on_room_music_started.bind(room))
			room.cleared.connect(_on_room_music_cleared.bind(room))
		_connect_room_music(child)

func _on_room_music_started(room: Room) -> void:
	var combat: AudioStream = room.music_override if room.music_override else combat_music
	if combat:
		Audio.play_music(combat)
	if room.mute_ambience:
		Audio.play_ambience(null)

func _on_room_music_cleared(room: Room) -> void:
	if music:
		Audio.play_music(music)
	if room.mute_ambience and ambience:
		Audio.play_ambience(ambience)
