extends TileMapLayer

const WORLD_COLLISION_LAYER := 1

## Cria oclusores de luz nos mesmos retângulos das paredes: uma luz com "cast_shadows" ligado
## não atravessa parede. Nenhuma luz projeta sombra por padrão (custa desempenho)
@export var build_light_occluders := true


func _ready() -> void:
	var static_body := StaticBody2D.new()
	static_body.name = "WallsCollision"
	static_body.collision_layer = WORLD_COLLISION_LAYER
	static_body.collision_mask = 0
	add_child(static_body)

	# Junta os tiles em retângulos grandes (guloso: estica na horizontal, depois desce).
	# Menos shapes = menos emendas internas, que são onde os personagens enroscavam.
	var remaining: Dictionary = {}
	for cell: Vector2i in get_used_cells():
		remaining[cell] = true

	var cells := remaining.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))

	var tile_size := tile_set.tile_size
	for start: Vector2i in cells:
		if not remaining.has(start):
			continue
		var width := 1
		while remaining.has(start + Vector2i(width, 0)):
			width += 1
		var height := 1
		while _row_free(remaining, start + Vector2i(0, height), width):
			height += 1
		for y in height:
			for x in width:
				remaining.erase(start + Vector2i(x, y))
		_add_collision_rect(static_body, start, start + Vector2i(width - 1, height - 1), tile_size)


func _row_free(remaining: Dictionary, from: Vector2i, width: int) -> bool:
	for x in width:
		if not remaining.has(from + Vector2i(x, 0)):
			return false
	return true


func _add_collision_rect(
	static_body: StaticBody2D,
	first_cell: Vector2i,
	last_cell: Vector2i,
	tile_size: Vector2i
) -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(tile_size.x * (last_cell.x - first_cell.x + 1), tile_size.y * (last_cell.y - first_cell.y + 1))

	var collision_shape := CollisionShape2D.new()
	collision_shape.position = (map_to_local(first_cell) + map_to_local(last_cell)) / 2.0
	collision_shape.shape = shape
	static_body.add_child(collision_shape)

	if build_light_occluders:
		var half := shape.size / 2.0
		var polygon := OccluderPolygon2D.new()
		polygon.polygon = PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
		var occluder := LightOccluder2D.new()
		occluder.occluder = polygon
		occluder.position = collision_shape.position
		static_body.add_child(occluder)
