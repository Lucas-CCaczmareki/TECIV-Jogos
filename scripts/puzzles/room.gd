extends Area2D
class_name Room

# TDD 11 (Ciclo de uma Room): o jogador entra -> tranca as portas de entrada ->
# ondas de inimigos (definidas por RoomSpawn filhos) -> sala limpa -> abre as portas.
# Sala limpa não reativa.
# Cada onda só começa quando todos os inimigos da anterior morreram.
# Inimigo não nasce em cima do jogador: os Marker2D filhos da Room (SpawnPoints da cena
# e os próprios RoomSpawn) são os pontos possíveis de nascimento.

# ==============================================================================
# SIGNALS
# ==============================================================================
signal started
signal wave_started(wave_index: int)
signal cleared

enum State { IDLE, ACTIVE, CLEARED }

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
@export var room_id: StringName
## Música desta sala em combate no lugar da combat_music da chunk (sala do chefe). Vazio: a da chunk
@export var music_override: AudioStream
## Desliga o som ambiente da chunk enquanto a sala está em combate (sala do chefe: só a música)
@export var mute_ambience := false
## Zoom da câmera enquanto a sala está em combate (menor = mais aberto; o normal é 0.5). 0: não muda
@export_range(0.0, 2.0, 0.01) var camera_zoom := 0.0
## Esta sala só inicia ao retornar pelo sensor, depois de uma primeira travessia.
@export var activate_on_return := false
@export var requires_puzzle_2_completion := false
## Ponto de referência do bloqueador que marca a entrada de retorno.
@export var return_entry: Node2D
@export_range(1.0, 1000.0, 1.0) var return_entry_radius := 256.0
@export_range(0.0, 1000.0, 1.0) var start_after_entry_distance := 320.0
@export var enemy_container: Node2D
## Distância mínima (pixels do mundo; 1 tile = 80) entre o jogador e o ponto onde o inimigo nasce
@export_range(0.0, 1500.0, 10.0) var min_spawn_distance := 400.0
## Onde o jogador renasce depois de limpar a sala. Vazio: o próprio nó da Room (centro da arena)
@export var checkpoint_point: Marker2D
## Portas controladas pelo encontro; seus estados iniciais ficam configurados na cena.
@export var entry_doors: Array[Door] = []
@export var exit_doors: Array[Door] = []
## CollisionShapes sem porta visual, habilitados enquanto a sala estiver bloqueada.
@export var entry_blockers: Array[CollisionShape2D] = []
@export var exit_blockers: Array[CollisionShape2D] = []

# ==============================================================================
# ESTADO
# ==============================================================================
var state: State = State.IDLE

var _spawns: Array[RoomSpawn] = []
var _spawn_points: Array[Marker2D] = []
var _used_points: Array[Marker2D] = [] # já usados na onda atual
var _wave := -1
var _wave_count := 0
var _alive := 0   # inimigos vivos da onda
var _pending := 0 # inimigos da onda que ainda não nasceram (têm delay)
var _tracked_enemies: Dictionary = {}
var _wave_advance_queued := false
var _pending_entry_player: Node2D
var _was_active := false # já trancou nesta partida (a névoa some com fade só nesse caso)

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	set_physics_process(false)

	if activate_on_return and return_entry == null:
		push_error("Room '%s' exige return_entry para ativar no retorno." % name)

	if enemy_container == null:
		enemy_container = Node2D.new()
		enemy_container.name = "%sEnemies" % name
		get_parent().add_child(enemy_container)
	enemy_container.child_entered_tree.connect(_on_enemy_entered)
	for enemy in enemy_container.get_children():
		_on_enemy_entered(enemy)

	for node in find_children("*", "RoomSpawn", true, false):
		var spawn := node as RoomSpawn
		_spawns.append(spawn)
		_wave_count = maxi(_wave_count, spawn.wave + 1)

	if _spawns.is_empty():
		push_warning("Room '%s' sem RoomSpawn." % name)

	for node in find_children("*", "Marker2D", true, false):
		if node != checkpoint_point:
			_spawn_points.append(node as Marker2D)

	if room_id == &"":
		room_id = Game.persistent_id(self) # sala sem id também é lembrada

	if Game.is_room_cleared(room_id):
		restore_as_cleared()
	else:
		_sync_fog_to_scene()

# bloqueios que já começam ligados na cena (ex: saída trancada até limpar a sala) já têm névoa
func _sync_fog_to_scene() -> void:
	for blocker in entry_blockers + exit_blockers:
		if is_instance_valid(blocker) and not blocker.disabled:
			var fog := FogGate.of(blocker)
			if fog:
				fog.set_active(true, true)

# Pro Game (G2): ao recarregar a chunk, salas já limpas voltam abertas e sem inimigos
func restore_as_cleared() -> void:
	state = State.CLEARED
	set_deferred("monitoring", false)
	_set_all_gates.call_deferred(true)

# ==============================================================================
# ENTRADA DO JOGADOR
# ==============================================================================
func _on_body_entered(body: Node2D) -> void:
	if state != State.IDLE or not body.is_in_group("player"):
		return
	if requires_puzzle_2_completion and not Game.puzzle_2_completed:
		return
	if activate_on_return:
		if not Game.has_room_been_traversed(room_id) or not _entered_at_return_entry(body):
			return
		if body.global_position.distance_to(return_entry.global_position) < start_after_entry_distance:
			_pending_entry_player = body
			set_physics_process(true)
			return
	_activate()

func _on_body_exited(body: Node2D) -> void:
	if body == _pending_entry_player:
		_pending_entry_player = null
		set_physics_process(false)
	if state == State.IDLE and activate_on_return and body.is_in_group("player"):
		Game.mark_room_traversed(room_id)

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_pending_entry_player):
		_pending_entry_player = null
		set_physics_process(false)
		return
	if _pending_entry_player.global_position.distance_to(return_entry.global_position) >= start_after_entry_distance:
		_pending_entry_player = null
		set_physics_process(false)
		_activate()

func _entered_at_return_entry(body: Node2D) -> bool:
	return is_instance_valid(return_entry) \
		and body.global_position.distance_to(return_entry.global_position) <= return_entry_radius

func _activate() -> void:
	_pending_entry_player = null
	set_physics_process(false)
	state = State.ACTIVE
	# o signal chega durante o flush de física; mexer em corpos aqui dá erro
	_start.call_deferred()

func _start() -> void:
	_was_active = true
	set_deferred("monitoring", false)
	_set_all_gates(false)
	started.emit()
	Events.room_started.emit(room_id)
	if camera_zoom > 0.0:
		Events.camera_zoom_requested.emit(camera_zoom)
	_next_wave()

# ==============================================================================
# ONDAS
# ==============================================================================
func _next_wave() -> void:
	if state != State.ACTIVE:
		return
	_wave += 1
	if _wave >= _wave_count:
		_clear()
		return

	var entries: Array[RoomSpawn] = []
	for spawn in _spawns:
		if spawn.wave == _wave:
			entries.append(spawn)
	if entries.is_empty():
		_next_wave()
		return

	wave_started.emit(_wave)
	_pending = entries.size()
	_used_points.clear()
	for spawn in entries:
		_spawn_enemy(spawn) # corrotinas rodam em paralelo (cada uma com seu delay)

func _spawn_enemy(spawn: RoomSpawn) -> void:
	if spawn.delay > 0.0:
		await get_tree().create_timer(spawn.delay).timeout
	if state != State.ACTIVE or not is_inside_tree():
		return

	_pending -= 1
	var scene := spawn.pick_scene()
	if scene == null:
		push_warning("RoomSpawn '%s' sem cena." % spawn.name)
		_check_wave_done()
		return

	var enemy: Node2D = scene.instantiate()
	# usa a escala da chunk (owner), ignorando a do grupo da arena, que deforma o inimigo
	enemy_container.global_scale = (owner as Node2D).global_scale
	enemy_container.add_child(enemy)
	enemy.global_position = _pick_spawn_point(spawn).global_position

# Escolhido na hora de nascer (depois do delay). O marcador do próprio RoomSpawn tem
# preferência; perto demais do jogador, sorteia outro afastado. Evita repetir ponto na onda
func _pick_spawn_point(spawn: RoomSpawn) -> Marker2D:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return spawn

	var farthest: Marker2D = spawn
	var far: Array[Marker2D] = []
	for point in _spawn_points:
		if not _is_walkable(point.global_position):
			continue
		var distance := point.global_position.distance_to(player.global_position)
		if distance >= min_spawn_distance:
			far.append(point)
		if distance > farthest.global_position.distance_to(player.global_position):
			farthest = point

	var free := far.filter(func(point: Marker2D) -> bool: return point not in _used_points)
	if not free.is_empty():
		far = free
	var chosen: Marker2D = farthest # nenhum longe o bastante: o mais distante que houver
	if spawn in far:
		chosen = spawn
	elif not far.is_empty():
		chosen = far.pick_random()
	_used_points.append(chosen)
	return chosen

# descarta ponto que caiu em parede ou fora do chão (a arena de cada sala tem um formato)
func _is_walkable(point: Vector2) -> bool:
	var map := get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) == 0: # malha ainda não sincronizada
		return true
	return NavigationServer2D.map_get_closest_point(map, point).distance_to(point) <= 8.0

func _on_enemy_entered(node: Node) -> void:
	if not node is Enemy:
		return
	var enemy := node as Enemy
	var instance_id := enemy.get_instance_id()
	if _tracked_enemies.has(instance_id):
		return
	_tracked_enemies[instance_id] = true
	_alive += 1
	enemy.tree_exited.connect(_on_enemy_gone.bind(instance_id), CONNECT_ONE_SHOT)

func _on_enemy_gone(instance_id: int) -> void:
	if not _tracked_enemies.has(instance_id):
		return
	_tracked_enemies.erase(instance_id)
	_alive = maxi(_alive - 1, 0)
	if state != State.ACTIVE or not is_inside_tree():
		return
	_check_wave_done()

func _check_wave_done() -> void:
	if _alive > 0 or _pending > 0 or _wave_advance_queued:
		return
	_wave_advance_queued = true
	_advance_wave_if_empty.call_deferred()

func _advance_wave_if_empty() -> void:
	await get_tree().process_frame
	_wave_advance_queued = false
	if state == State.ACTIVE and is_inside_tree() and _alive == 0 and _pending == 0:
		_next_wave()

# ==============================================================================
# FIM DA SALA E PASSAGENS (portas, bloqueios e névoa)
# ==============================================================================
func _clear() -> void:
	state = State.CLEARED
	_set_all_gates(true)
	cleared.emit()
	Events.room_cleared.emit(room_id)
	if camera_zoom > 0.0:
		Events.camera_zoom_requested.emit(0.0)
	Events.checkpoint_requested.emit((checkpoint_point if checkpoint_point else self).global_position)

func _set_all_gates(open: bool) -> void:
	_set_doors(entry_doors, open)
	_set_doors(exit_doors, open)
	_set_blockers(entry_blockers, not open)
	_set_blockers(exit_blockers, not open)

func _set_doors(doors: Array[Door], open: bool) -> void:
	for door in doors:
		if not is_instance_valid(door):
			continue
		if open:
			door.unlock()
			door.open()
		else:
			door.close()
			door.lock()

func _set_blockers(blockers: Array[CollisionShape2D], blocked: bool) -> void:
	for blocker in blockers:
		if is_instance_valid(blocker):
			blocker.set_deferred("disabled", not blocked)
			# bloqueio sem porta visual: a névoa mostra que a passagem está trancada
			var fog := FogGate.of(blocker)
			if fog:
				fog.set_active(blocked, state == State.CLEARED and not blocked and not _was_active)
