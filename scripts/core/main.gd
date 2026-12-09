extends Node
class_name Main

# Cena raiz (TDD 02): alterna entre menu, cutscenes e a partida (World).
# O Game (autoload) pede as trocas; aqui só se monta/desmonta as cenas.

@export var menu_scene: PackedScene
@export var cutscene_scene: PackedScene
@export var world_scene: PackedScene
## Abertura ao iniciar pelo menu. Deixe vazio pra ir direto pro jogo.
@export var opening_cutscene: CutsceneData
## Final da demonstração, depois do boss. Vazio: volta direto pro menu
@export var ending_cutscene: CutsceneData

var _current: Node

func _ready() -> void:
	show_menu()

func show_menu() -> void:
	var menu := menu_scene.instantiate() as MainMenu
	menu.start_pressed.connect(start_game.bind(true), CONNECT_DEFERRED)
	menu.phase_selected.connect(start_phase, CONNECT_DEFERRED)
	_swap(menu)

# nova partida: abertura (se houver e for pedida) e depois o mundo
func start_game(play_opening: bool) -> void:
	Game.new_run()
	if play_opening and opening_cutscene and not opening_cutscene.pages.is_empty():
		var cutscene := cutscene_scene.instantiate() as CutsceneScreen
		cutscene.finished.connect(start_world, CONNECT_DEFERRED)
		_swap(cutscene)
		cutscene.play(opening_cutscene)
	else:
		start_world()

# seleção de fase no menu: sem a abertura, já com o estado montado pro começo da fase
func start_phase(phase: int) -> void:
	Game.new_run()
	Game.setup_phase(phase)
	start_world()

# fim da demonstração (boss derrotado): cutscene final e depois o menu
func show_ending() -> void:
	if ending_cutscene == null or ending_cutscene.pages.is_empty():
		show_menu()
		return
	var cutscene := cutscene_scene.instantiate() as CutsceneScreen
	cutscene.finished.connect(show_menu, CONNECT_DEFERRED)
	_swap(cutscene)
	cutscene.play(ending_cutscene)

# monta o World do zero (também usado pelo respawn, que mantém o estado do Game)
func start_world() -> void:
	_swap(world_scene.instantiate())

func _swap(node: Node) -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if is_instance_valid(_current):
		# tira da árvore na hora: senão o player antigo ainda estaria no grupo "player"
		remove_child(_current)
		_current.queue_free()
	_current = node
	add_child(node)
