extends Node2D

@export var player_scene: PackedScene
@export var chunks_scene: PackedScene
## Vidas conectadas: a morte do lobo também encerra a partida. Desligue pra testar com calma.
@export var linked_lives := true
@export var game_over_delay := 1.2 # tempo da morte na tela antes do game over
@export_group("Testes")
## Nasce com todas as armas do WeaponManager. Ignorado no jogo exportado em release
@export var start_with_all_weapons := false
## Nasce com o lobo junto, como se já tivesse feito o encontro do Puzzle 2. Ignorado no jogo exportado em release
@export var start_with_companion := false
@export_group("")

var _run_failed := false

func _ready() -> void:
	# antes da chunk entrar: com companion_met ligado, a Chunk faz o lobo nascer ao lado do
	# PlayerSpawnPoint e a Chunk_1_1 não dispara o encontro (que criaria um segundo lobo)
	if start_with_companion and OS.is_debug_build():
		Game.companion_met = true
	var chunk_manager := chunks_scene.instantiate() as ChunkManager
	var initial_chunk := chunk_manager.prepare_initial_chunk()
	if initial_chunk == null:
		return
	var spawn_point := initial_chunk.get_node_or_null("PlayerSpawnPoint") as Marker2D
	if spawn_point == null:
		push_error("A chunk inicial precisa de um PlayerSpawnPoint.")
		return

	var player := player_scene.instantiate() as Node2D
	# a chunk ainda está fora da árvore: global_position ignoraria a escala/posição dela
	player.global_position = initial_chunk.transform * spawn_point.position
	add_child(player)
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
	weapon_manager.weapon_changed.connect($HudManager.bind_weapon)
	$HudManager.bind_weapon(weapon_manager.get_weapon())

func _on_node_added(node: Node) -> void:
	if node.is_in_group("companion"):
		# espera o _ready pros componentes já terem os valores iniciais
		node.ready.connect(_bind_companion.bind(node), CONNECT_ONE_SHOT)

func _bind_companion(companion: Character) -> void:
	$HudManager.bind_companion(companion)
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
