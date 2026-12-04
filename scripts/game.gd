extends Node

var cleared_rooms: Dictionary = {}
var traversed_rooms: Dictionary = {}
var companion_met := false
var puzzle_2_completed := false
var objective := "" # mostrado no pause
# checkpoint da troca de chunk: vazio = chunk inicial
var checkpoint_chunk := ""
var checkpoint_weapons: Array[PackedScene] = []

const MAIN_SCENE := "res://scenes/Main.tscn"

func _ready() -> void:
	Events.room_cleared.connect(_on_room_cleared)

func is_room_cleared(room_id: StringName) -> bool:
	return cleared_rooms.has(room_id)

func has_room_been_traversed(room_id: StringName) -> bool:
	return traversed_rooms.has(room_id)

func mark_room_traversed(room_id: StringName) -> void:
	if room_id == &"":
		push_warning("Uma Room foi atravessada sem room_id; o progresso não poderá ser restaurado.")
		return
	traversed_rooms[room_id] = true

func _on_room_cleared(room_id: StringName) -> void:
	if room_id == &"":
		push_warning("Uma Room foi limpa sem room_id; o progresso não poderá ser restaurado.")
		return
	cleared_rooms[room_id] = true

# ==============================================================================
# FLUXO DA PARTIDA (TDD 11): quem monta as cenas é o Main
# ==============================================================================
# zera o progresso da partida
func new_run() -> void:
	cleared_rooms.clear()
	traversed_rooms.clear()
	companion_met = false
	puzzle_2_completed = false
	objective = ""
	checkpoint_chunk = ""
	checkpoint_weapons.clear()

func save_checkpoint(chunk_path: String, weapons: Array[PackedScene]) -> void:
	checkpoint_chunk = chunk_path
	checkpoint_weapons = weapons

# continua depois do game over: recarrega o mundo mantendo o progresso.
# Volta pro PlayerSpawnPoint da chunk do último checkpoint (ou da inicial)
func respawn() -> void:
	_with_main(func(main: Main): main.start_world())

# nova partida, a partir do tutorial (o pause pula a abertura)
func restart(skip_cutscene := true) -> void:
	if not get_tree().current_scene is Main:
		new_run() # sem Main o start_game não roda, então zera aqui
	_with_main(func(main: Main): main.start_game(not skip_cutscene))

func go_to_menu() -> void:
	_with_main(func(main: Main): main.show_menu(), true)

# deferido: estas chamadas vêm de botões que estão dentro da cena que vai ser trocada
func _with_main(action: Callable, menu_fallback := false) -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	var main := get_tree().current_scene as Main
	if main:
		action.call_deferred(main)
	elif menu_fallback:
		get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)
	else:
		get_tree().reload_current_scene.call_deferred() # rodando o World direto (F6)
