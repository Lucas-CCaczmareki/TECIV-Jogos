extends Node2D

@export var player_scene: PackedScene
@export var chunks_scene: PackedScene
## Vidas conectadas: a morte do lobo também encerra a partida. Desligue pra testar com calma.
@export var linked_lives := true
@export var game_over_delay := 1.2 # tempo da morte na tela antes do game over
## Tempo (s) entre derrotar o boss e o fim da demonstração (a sala abre e o checkpoint salva antes)
@export var ending_delay := 3.0
## Brilho do cenário com o menu do lobo aberto (1 = normal). Personagens não escurecem
@export var wolf_menu_brightness := Color(0.78, 0.8, 0.84)
@export var wolf_menu_fade := 0.15
@export_group("Testes")
## Nasce com todas as armas do WeaponManager. Ignorado no jogo exportado em release
@export var start_with_all_weapons := false
## Nasce com o lobo junto, como se já tivesse feito o encontro do Puzzle 2. Ignorado no jogo exportado em release
@export var start_with_companion := false
## Nasce com as 4 skills do lobo liberadas. Ignorado no jogo exportado em release
@export var start_with_all_wolf_skills := false
## Nasce com a Runa extra (3º slot de skill do lobo). Ignorado no jogo exportado em release
@export var start_with_wolf_rune := false
## Mostra sobre o lobo a ação da IA e as notas de cada ação. Ignorado no jogo exportado em release
@export var show_wolf_ai_debug := false
## Nasce com os 4 power-ups permanentes (2 equipados). Ignorado no jogo exportado em release
@export var start_with_all_permanents := false
## Começa nesta chunk em vez da inicial do ChunkManager (ex: scenes/_dev/EnemyArena.tscn, a arena
## dos inimigos). Um checkpoint salvo continua valendo. Ignorado no jogo exportado em release
@export var test_start_chunk: PackedScene
## Ignora o escuro das chunks (mapa claro pra editar e testar). Ignorado no jogo exportado em release
@export var ignore_chunk_darkness := false
@export_group("")

var _run_failed := false
var _player: Character
var _chunk_manager: ChunkManager
var _dim_tween: Tween

# Escurecimento do menu do lobo: uma luz de subtração do tamanho da tela que só afeta a camada
# de luz 1 (cenário). Não é CanvasModulate pra não brigar com a ambientação das áreas
# (só pode haver um CanvasModulate por canvas) e pra não tirar a iluminação dos personagens
@onready var _world_dim: PointLight2D = $WolfMenuDim

func _ready() -> void:
	_setup_world_dim()
	Events.wolf_menu_opened.connect(_fade_world.bind(true))
	Events.wolf_menu_closed.connect(_fade_world.bind(false))
	Events.checkpoint_requested.connect(_on_checkpoint_requested)
	Events.boss_defeated.connect(_on_boss_defeated)
	# antes da chunk entrar: com companion_met ligado, a Chunk faz o lobo nascer ao lado do
	# PlayerSpawnPoint e a Chunk1 não dispara o encontro (que criaria um segundo lobo)
	if start_with_companion and OS.is_debug_build():
		Game.companion_met = true
	# antes do lobo nascer: ele lê as skills equipadas do Game no _ready
	if start_with_wolf_rune and OS.is_debug_build():
		Game.set_wolf_extra_slot(true)
	if start_with_all_wolf_skills and OS.is_debug_build():
		Game.unlock_all_wolf_skills()
	if start_with_all_permanents and OS.is_debug_build():
		for id in Game.PERMANENTS:
			Game.add_permanent(id)
	var chunk_manager := chunks_scene.instantiate() as ChunkManager
	if test_start_chunk and OS.is_debug_build():
		chunk_manager.initial_chunk = test_start_chunk
	chunk_manager.ignore_darkness = ignore_chunk_darkness and OS.is_debug_build()
	var initial_chunk := chunk_manager.prepare_initial_chunk()
	if initial_chunk == null:
		return
	var spawn_point := initial_chunk.get_node_or_null("PlayerSpawnPoint") as Marker2D
	if spawn_point == null:
		push_error("A chunk inicial precisa de um PlayerSpawnPoint.")
		return

	# seleção de fase: nasce num nó da chunk (ex.: porta do chefe), que vira o checkpoint
	if not Game.checkpoint_marker.is_empty():
		var marker := initial_chunk.get_node_or_null(Game.checkpoint_marker) as Node2D
		if marker:
			Game.checkpoint_position = _transform_in(initial_chunk, marker) * Vector2.ZERO
		Game.checkpoint_marker = ""

	var player := player_scene.instantiate() as Node2D
	# a chunk ainda está fora da árvore: global_position ignoraria a escala/posição dela
	player.global_position = initial_chunk.transform * spawn_point.position
	if Game.checkpoint_position.is_finite():
		player.global_position = Game.checkpoint_position
	add_child(player)
	_player = player as Character
	_chunk_manager = chunk_manager
	$HudManager.bind_player(player as Character)
	(player as Character).health.died.connect(_fail.bind(&"player"))
	# o lobo nasce no meio da partida: liga a HUD quando ele entrar na árvore
	get_tree().node_added.connect(_on_node_added)
	add_child(chunk_manager)

	var weapon_manager := player.get_node("WeaponManager") as WeaponManager
	# renascendo num checkpoint: devolve as armas que o jogador tinha ao chegar nele
	for scene in Game.checkpoint_weapons:
		weapon_manager.grant_weapon(scene)
	if start_with_all_weapons and OS.is_debug_build():
		weapon_manager.unlock_configured_weapons()
	# só depois de devolver as armas, pra não salvar a lista pela metade
	weapon_manager.weapon_granted.connect(func(): Game.save_weapons(weapon_manager.get_owned_scenes()))
	# dicas: primeira arma (atirar/recarregar), segunda (trocar) e primeiro item
	weapon_manager.weapon_granted.connect(func():
		Events.tutorial_requested.emit(&"shoot" if weapon_manager.get_owned_scenes().size() <= 1 else &"switch"))
	var inventory := player.get_node_or_null("Inventory") as Inventory
	if inventory:
		inventory.changed.connect(func():
			if not inventory.items().is_empty():
				Events.tutorial_requested.emit(&"item"))
	weapon_manager.weapon_changed.connect($HudManager.bind_weapon)
	$HudManager.bind_weapon(weapon_manager.get_weapon())

# transform de node até a raiz (chunk ainda fora da árvore, sem global_transform)
func _transform_in(root: Node2D, node: Node2D) -> Transform2D:
	var t := node.transform
	var parent := node.get_parent()
	while parent != null and parent != root:
		if parent is Node2D:
			t = (parent as Node2D).transform * t
		parent = parent.get_parent()
	return root.transform * t

# único lugar que salva checkpoint
func _on_checkpoint_requested(spawn_position: Vector2) -> void:
	# o lobo pode limpar a sala durante o game over: salvar ali renasceria numa partida perdida
	if _run_failed or _player.health.health <= 0:
		return
	var weapon_manager := _player.get_node("WeaponManager") as WeaponManager
	Game.save_checkpoint(_chunk_manager.current_chunk_path(), spawn_position, weapon_manager.get_owned_scenes())
	Events.checkpoint_saved.emit()

func _on_boss_defeated() -> void:
	await get_tree().create_timer(ending_delay).timeout
	if not _run_failed and is_inside_tree():
		Game.finish_demo()

func _setup_world_dim() -> void:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	_world_dim.texture = ImageTexture.create_from_image(image)
	_world_dim.texture_scale = 2000.0 # cobre a tela com qualquer zoom
	_world_dim.blend_mode = Light2D.BLEND_MODE_SUB
	_world_dim.color = Color.WHITE - wolf_menu_brightness # subtrai o que falta pro brilho
	_world_dim.color.a = 1.0
	_world_dim.range_item_cull_mask = 1 # só o cenário
	_world_dim.energy = 0.0
	_world_dim.enabled = false

func _process(_delta: float) -> void:
	if _world_dim.enabled:
		var camera := get_viewport().get_camera_2d()
		if camera != null:
			_world_dim.global_position = camera.get_screen_center_position()

# o tween usa tempo real (o menu põe o jogo em câmera lenta)
func _fade_world(dim: bool) -> void:
	if _dim_tween:
		_dim_tween.kill()
	_world_dim.enabled = true
	_dim_tween = create_tween().set_ignore_time_scale(true)
	_dim_tween.tween_property(_world_dim, "energy", 1.0 if dim else 0.0, wolf_menu_fade)
	if not dim:
		_dim_tween.tween_callback(func(): _world_dim.enabled = false)

func _on_node_added(node: Node) -> void:
	if node.is_in_group("companion"):
		# espera o _ready pros componentes já terem os valores iniciais
		node.ready.connect(_bind_companion.bind(node), CONNECT_ONE_SHOT)

func _bind_companion(companion: Character) -> void:
	$HudManager.bind_companion(companion)
	if show_wolf_ai_debug and OS.is_debug_build() and companion is Companion and (companion as Companion).brain:
		(companion as Companion).brain.enable_debug()
	companion.health.died.connect(_on_companion_died)

func _on_companion_died() -> void:
	if linked_lives:
		_fail(&"companion")

func _fail(reason: StringName) -> void:
	if _run_failed:
		return
	_run_failed = true
	await get_tree().create_timer(game_over_delay).timeout
	Events.run_failed.emit(reason)
