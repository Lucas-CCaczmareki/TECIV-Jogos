extends Node2D
class_name ChunkManager

# Mantém a chunk ativa e faz a transição entre elas (TDD 02 e 11).
# Player e Companion são filhos do World e persistem: só mudam de posição.

const FADE_TIME := 0.4
const MESSAGE_TIME := 1.2
const COMPANION_OFFSET := Vector2(80, 0)

@export var initial_chunk: PackedScene
var _prepared_chunk: Node2D
var _chunk: Node2D
var _fade: ColorRect
var _message: Label
var _transitioning := false
## Debug (World, grupo Testes): ignora o escuro das chunks, mapa claro pra editar/testar
var ignore_darkness := false
const AMBIENT_ZONE_FADE := 0.6
var _ambient: CanvasModulate # luz geral da chunk (só um por canvas)
var _ambient_tween: Tween
var _base_clear_color: Color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color", Color.BLACK)
var _zones: Array = [] # [id, cor] das AmbientZone com o jogador dentro (a última vale)

# no respawn, a chunk do checkpoint vale mais que a inicial
func prepare_initial_chunk() -> Node2D:
	if _prepared_chunk != null:
		return _prepared_chunk
	var scene := initial_chunk
	if not Game.checkpoint_chunk.is_empty():
		scene = load(Game.checkpoint_chunk) as PackedScene
	if scene == null:
		push_error("ChunkManager '%s' não tem uma chunk inicial configurada." % name)
		return null
	_prepared_chunk = scene.instantiate() as Node2D
	return _prepared_chunk

func _ready() -> void:
	_create_fade()
	_ambient = CanvasModulate.new()
	_ambient.name = "Ambiente"
	add_child(_ambient)
	Events.ambient_zone_entered.connect(_on_ambient_zone_entered)
	Events.ambient_zone_exited.connect(_on_ambient_zone_exited)
	var chunk := prepare_initial_chunk()
	if chunk != null:
		_enter_chunk(chunk)

func current_chunk_path() -> String:
	return _chunk.scene_file_path

func _enter_chunk(chunk: Node2D) -> void:
	_chunk = chunk
	add_child(chunk)
	for node in chunk.find_children("*", "ChunkExit", true, false):
		(node as ChunkExit).exit_reached.connect(_on_exit_reached)
	_zones.clear()
	apply_ambient(0.0)
	if chunk is Chunk:
		Events.chunk_changed.emit(chunk.chunk_id)

# ==============================================================================
# AMBIENTE (escuro da chunk e AmbientZones)
# ==============================================================================
## Reaplica a luz geral (cor da última zona com o jogador dentro, ou a da chunk)
func apply_ambient(fade_time := AMBIENT_ZONE_FADE) -> void:
	var target := Color.WHITE
	if not ignore_darkness:
		if not _zones.is_empty():
			target = _zones.back()[1]
		elif _chunk is Chunk:
			target = (_chunk as Chunk).ambient_color
	if _ambient_tween:
		_ambient_tween.kill()
	if fade_time <= 0.0:
		_set_ambient(target)
		return
	_ambient_tween = create_tween()
	_ambient_tween.tween_method(_set_ambient, _ambient.color, target, fade_time)

# o vazio fora do mapa é a cor de fundo do projeto: escurece junto, senão fica mais claro que as paredes
func _set_ambient(color: Color) -> void:
	_ambient.color = color
	RenderingServer.set_default_clear_color(_base_clear_color * color)

func _exit_tree() -> void:
	RenderingServer.set_default_clear_color(_base_clear_color)

func _on_ambient_zone_entered(zone_id: int, color: Color, fade_time: float) -> void:
	_zones = _zones.filter(func(z): return z[0] != zone_id)
	_zones.append([zone_id, color])
	apply_ambient(fade_time)

func _on_ambient_zone_exited(zone_id: int, fade_time: float) -> void:
	_zones = _zones.filter(func(z): return z[0] != zone_id)
	apply_ambient(fade_time)

func _on_exit_reached(next_chunk: String, message: String) -> void:
	if _transitioning:
		return
	var scene := load(next_chunk) as PackedScene
	if scene == null:
		push_error("Não foi possível carregar a chunk '%s'." % next_chunk)
		return
	_transition(scene, next_chunk, message)

func _transition(scene: PackedScene, path: String, message: String) -> void:
	_transitioning = true
	var player := get_tree().get_first_node_in_group("player") as Character
	var companion := get_tree().get_first_node_in_group("companion") as Companion

	# congela quem está em jogo durante o fade (sem pausar a árvore, que é do HudManager)
	if player.get("is_dodging") == true:
		player.call("_end_dodge")
	var frozen: Array[Node] = [_chunk, player]
	if companion != null:
		frozen.append(companion)
	for node in frozen:
		node.process_mode = Node.PROCESS_MODE_DISABLED

	_message.text = message
	await _fade_to(1.0)

	remove_child(_chunk)
	_chunk.queue_free()
	for projectile in get_tree().get_nodes_in_group("projectiles"):
		for child in projectile.get_children():
			child.queue_free()

	var chunk := scene.instantiate() as Node2D
	var spawn := chunk.get_node_or_null("PlayerSpawnPoint") as Marker2D
	var spawn_pos := player.global_position
	if spawn == null:
		push_error("A chunk '%s' precisa de um PlayerSpawnPoint." % path)
	else:
		# move antes de a chunk entrar, pra ninguém dela ver o jogador na posição antiga
		# a chunk ainda está fora da árvore: global_position ignoraria a escala/posição dela
		spawn_pos = global_transform * chunk.transform * spawn.position
		player.global_position = spawn_pos
		player.velocity = Vector2.ZERO
		if companion != null:
			companion.global_position = spawn_pos + COMPANION_OFFSET
			companion.velocity = Vector2.ZERO
			companion.follow()
	_enter_chunk(chunk)

	player.process_mode = Node.PROCESS_MODE_INHERIT
	if companion != null:
		companion.process_mode = Node.PROCESS_MODE_INHERIT
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.reset_smoothing()

	Events.checkpoint_requested.emit(spawn_pos)

	await get_tree().create_timer(MESSAGE_TIME).timeout
	await _fade_to(0.0)
	_transitioning = false

func _create_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5 # por cima da HUD
	add_child(layer)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)

	_message = Label.new()
	_message.set_anchors_preset(Control.PRESET_FULL_RECT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 28)
	_fade.add_child(_message)

func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", alpha, FADE_TIME)
	await tween.finished
