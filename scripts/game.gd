extends Node

var cleared_rooms: Dictionary = {}
var traversed_rooms: Dictionary = {}
var companion_met := false
var puzzle_2_completed := false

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
