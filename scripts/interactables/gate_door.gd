class_name GateDoor
extends Door

# Porta desenhada nos tiles da parede (ex.: os portões de grade da Chunk2). As células dela ficam
# numa no_collision_areas da Walls (filho "SemParede"), então quem bloqueia é o BlockingBody da
# Door. Ao abrir, os tiles da porta somem com um fade; ao fechar, voltam. A Chunk refaz a malha
# de navegação pelo sinal opened/closed da Door.

## Camada onde a porta está desenhada
@export var tiles: TileMapLayer
## Células da porta que somem ao abrir (o resto do portão continua desenhado)
@export var door_cells: Array[Vector2i] = []
@export var fade_time := 0.35

var _saved := {} # célula → [source, atlas_coords, alternative]


func _ready() -> void:
	if tiles:
		for cell in door_cells:
			_saved[cell] = [tiles.get_cell_source_id(cell), tiles.get_cell_atlas_coords(cell), tiles.get_cell_alternative_tile(cell)]
	super()


func _play_state_animation(open_state: bool, animate: bool) -> void:
	if tiles == null:
		return
	for cell in door_cells:
		if open_state:
			if animate:
				_fade_out(cell)
			tiles.erase_cell(cell)
		elif _saved.has(cell):
			var data: Array = _saved[cell]
			tiles.set_cell(cell, data[0], data[1], data[2])


# cópia do tile que sobe um pouco e some (a porta "abrindo")
func _fade_out(cell: Vector2i) -> void:
	var source := tiles.tile_set.get_source(tiles.get_cell_source_id(cell)) as TileSetAtlasSource
	if source == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = source.texture
	ghost.region_enabled = true
	ghost.region_rect = source.get_tile_texture_region(tiles.get_cell_atlas_coords(cell))
	ghost.position = tiles.map_to_local(cell)
	ghost.z_index = tiles.z_index
	tiles.add_child(ghost)
	var tween := ghost.create_tween().set_parallel()
	tween.tween_property(ghost, "modulate:a", 0.0, fade_time)
	tween.tween_property(ghost, "position:y", ghost.position.y - 6.0, fade_time)
	tween.chain().tween_callback(ghost.queue_free)
