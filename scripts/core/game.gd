extends Node

var cleared_rooms: Dictionary = {}
var traversed_rooms: Dictionary = {}
var solved_puzzles: Dictionary = {}
var consumed_objects: Dictionary = {} # baús abertos e inimigos do mapa derrotados
var companion_met := false
var puzzle_2_completed := false
var objective := "" # mostrado no pause
# checkpoint (puzzle concluído, sala limpa ou troca de chunk): vazio = chunk inicial
var checkpoint_chunk := ""
var checkpoint_position := Vector2.INF # INF = PlayerSpawnPoint da chunk
var checkpoint_marker := "" # seleção de fase: caminho do nó (na chunk) onde nascer. O World converte em checkpoint_position
var checkpoint_weapons: Array[PackedScene] = []
## Bolsa do Inventory (curas e temporários): {"items": [[ItemData, qtd], ...], "slots": [ItemData ou null x4], "active": int}.
## Salva a cada mudança, como as armas: o game over não devolve nem tira itens
var inventory_state := {}
## Chave da cela do lobo (Chunk1, a chave do esgoto): SIM na conversa solta o lobo
var has_cell_key := false
var tutorials_seen: Dictionary = {} # dicas de controle já mostradas nesta partida (TutorialPopup)

# Skills do lobo (TDD 08/10): liberadas e equipadas ficam aqui e voltam no respawn.
# Começa com Trocar posição e Proteger; Atrair vem do Chest2 da Chunk1 e Restringir do
# Bau_Ilha da Chunk2 (Chest.wolf_skill)
# 2 slots; a Runa extra (wolf_extra_slot) dá o 3º
const WOLF_SKILLS := {
	&"swap": "res://resources/wolf_skills/swap.tres",
	&"taunt": "res://resources/wolf_skills/taunt.tres",
	&"restrain": "res://resources/wolf_skills/restrain.tres",
	&"protect": "res://resources/wolf_skills/protect.tres",
}
const WOLF_DEFAULT_SKILLS: Array[StringName] = [&"swap", &"protect"]
const WOLF_BASE_SLOTS := 2
var wolf_skills_unlocked: Array[StringName] = WOLF_DEFAULT_SKILLS.duplicate()
var wolf_skills_equipped: Array[StringName] = WOLF_DEFAULT_SKILLS.duplicate() # "" = slot vazio
var wolf_extra_slot := false # Runa extra

# Power-ups permanentes da partida (TDD 10): obtidos e equipados ficam aqui e voltam no respawn
const PERMANENTS := {
	&"cartucheira": "res://resources/items/cartucheira.tres",
	&"elo_reforcado": "res://resources/items/elo_reforcado.tres",
	&"coldre_extra": "res://resources/items/coldre_extra.tres",
	&"runa_extra": "res://resources/items/runa_extra.tres",
}
const PERMANENT_SLOTS := 2
var permanents_owned: Array[StringName] = []
var permanents_equipped: Array[StringName] = [&"", &""] # "" = slot vazio

const MAIN_SCENE := "res://scenes/Main.tscn"

func _ready() -> void:
	Events.room_cleared.connect(_on_room_cleared)
	Events.puzzle_solved.connect(_on_puzzle_solved)
	Events.object_consumed.connect(_on_object_consumed)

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

func is_puzzle_solved(puzzle_id: StringName) -> bool:
	return solved_puzzles.has(puzzle_id)

func _on_puzzle_solved(puzzle_id: StringName) -> void:
	solved_puzzles[puzzle_id] = true

func is_consumed(object_id: StringName) -> bool:
	return consumed_objects.has(object_id)

func _on_object_consumed(object_id: StringName) -> void:
	consumed_objects[object_id] = true

# id que se repete a cada vez que a cena é montada: cena dona do nó + caminho dentro dela
func persistent_id(node: Node) -> StringName:
	if node.owner == null:
		return StringName(str(node.get_path()))
	return StringName("%s:%s" % [node.owner.scene_file_path, node.owner.get_path_to(node)])

# ==============================================================================
# FLUXO DA PARTIDA (TDD 11): quem monta as cenas é o Main
# ==============================================================================
# zera o progresso da partida
func new_run() -> void:
	cleared_rooms.clear()
	traversed_rooms.clear()
	solved_puzzles.clear()
	consumed_objects.clear()
	companion_met = false
	puzzle_2_completed = false
	objective = ""
	checkpoint_chunk = ""
	checkpoint_position = Vector2.INF
	checkpoint_marker = ""
	checkpoint_weapons = [] # não usar clear(): o array pode ser o mesmo de quem salvou
	inventory_state = {}
	has_cell_key = false
	tutorials_seen.clear()
	wolf_skills_unlocked = WOLF_DEFAULT_SKILLS.duplicate()
	wolf_skills_equipped = WOLF_DEFAULT_SKILLS.duplicate()
	wolf_extra_slot = false
	permanents_owned.clear()
	permanents_equipped = [&"", &""]

# ==============================================================================
# SELEÇÃO DE FASE (menu principal)
# ==============================================================================
# Fase 1: começo da Chunk1. Fase 2: começo da Chunk2, com o lobo e o que o jogador teria até ali.
# Fase 3: na porta do chefe, com o puzzle dos totens resolvido, as 4 armas, itens e os permanentes
const PHASE_CHUNK_1 := "res://scenes/world/Chunk1.tscn"
const PHASE_CHUNK_2 := "res://scenes/world/Chunk2.tscn"
const PHASE_3_MARKER := "Puzzle_Boss/checkpoint_boss"
const PHASE_3_PUZZLE := &"res://scenes/world/Chunk2.tscn:Puzzle_Boss/Puzzle_Boss_controler"
const WEAPON_REVOLVER := "res://scenes/combat/weapons/Revolver.tscn"
const WEAPON_SHOTGUN := "res://scenes/combat/weapons/Shotgun.tscn"
const WEAPON_SMG := "res://scenes/combat/weapons/Smg.tscn"
const WEAPON_SNIPER := "res://scenes/combat/weapons/Sniper.tscn"

## Monta o estado da partida pra começar na fase (chamar depois do new_run)
func setup_phase(phase: int) -> void:
	if phase <= 1:
		checkpoint_chunk = PHASE_CHUNK_1
		return
	checkpoint_chunk = PHASE_CHUNK_2
	companion_met = true
	puzzle_2_completed = true
	has_cell_key = true
	# o que a Chunk1 dá: escopeta e Sniper nos baús, Atrair no Chest2
	var weapons: Array[PackedScene] = [load(WEAPON_REVOLVER), load(WEAPON_SHOTGUN), load(WEAPON_SNIPER)]
	unlock_wolf_skill(&"taunt")
	var items := {"cura_a": 2, "cura_b": 1, "cura_c": 1}
	if phase >= 3:
		checkpoint_marker = PHASE_3_MARKER
		solved_puzzles[PHASE_3_PUZZLE] = true
		weapons.append(load(WEAPON_SMG)) # Bau_Lateral da Chunk2
		unlock_wolf_skill(&"restrain") # Bau_Ilha da Chunk2
		items = {"cura_a": 3, "cura_b": 2, "cura_c": 2, "veu": 1, "furia": 1}
		for id in PERMANENTS:
			add_permanent(id)
		permanents_equipped = [&"cartucheira", &"coldre_extra"]
		_permanents_changed()
	checkpoint_weapons = weapons
	var saved := []
	for id in items:
		saved.append([load("res://resources/items/%s.tres" % id), items[id]])
	var slots := []
	for i in Inventory.SLOT_COUNT:
		slots.append(saved[i][0] if i < saved.size() else null)
	inventory_state = {"items": saved, "slots": slots, "active": 0}

# ==============================================================================
# POWER-UPS PERMANENTES
# ==============================================================================
func get_permanent(id: StringName) -> ItemData:
	return load(PERMANENTS[id]) as ItemData if PERMANENTS.has(id) else null

## Obtém o permanente; com slot livre, já equipa
func add_permanent(id: StringName) -> void:
	if not PERMANENTS.has(id) or id in permanents_owned:
		return
	permanents_owned.append(id)
	var free := permanents_equipped.find(&"")
	if free != -1:
		permanents_equipped[free] = id
	_permanents_changed()

## Põe o permanente no slot. Se ele já estava no outro, os dois trocam
func equip_permanent(slot: int, id: StringName) -> void:
	if slot < 0 or slot >= PERMANENT_SLOTS or not id in permanents_owned:
		return
	var previous := permanents_equipped.find(id)
	if previous == slot:
		return
	if previous != -1:
		permanents_equipped[previous] = permanents_equipped[slot]
	permanents_equipped[slot] = id
	_permanents_changed()

## Produto de um multiplicador (ex.: "ammo_mult") entre os equipados
func permanent_mult(property: StringName) -> float:
	var total := 1.0
	for id in permanents_equipped:
		var item := get_permanent(id)
		if item:
			total *= float(item.get(property))
	return total

## Algum equipado liga essa opção (ex.: "extra_weapon_slot")?
func permanent_flag(property: StringName) -> bool:
	return permanents_equipped.any(func(id): return get_permanent(id) != null and get_permanent(id).get(property))

func _permanents_changed() -> void:
	# sem a Runa, a 3ª skill deixa de estar equipada (senão ficaria presa no inventário)
	if wolf_skills_equipped.size() > wolf_skill_slots():
		wolf_skills_equipped.resize(wolf_skill_slots())
	Events.permanents_changed.emit()
	Events.wolf_skills_changed.emit()

# ==============================================================================
# SKILLS DO LOBO
# ==============================================================================
func wolf_skill_slots() -> int:
	return WOLF_BASE_SLOTS + (1 if wolf_extra_slot or permanent_flag(&"extra_skill_slot") else 0)

func get_wolf_skill(id: StringName) -> WolfSkill:
	return load(WOLF_SKILLS[id]) as WolfSkill if WOLF_SKILLS.has(id) else null

## Skills equipadas, na ordem das teclas (slots vazios ficam de fora)
func equipped_wolf_skills() -> Array[WolfSkill]:
	var skills: Array[WolfSkill] = []
	for i in mini(wolf_skills_equipped.size(), wolf_skill_slots()):
		var skill := get_wolf_skill(wolf_skills_equipped[i])
		if skill:
			skills.append(skill)
	return skills

func unlock_wolf_skill(id: StringName) -> void:
	if not WOLF_SKILLS.has(id) or id in wolf_skills_unlocked:
		return
	wolf_skills_unlocked.append(id)
	# slot vazio sobrando: já equipa
	var free := wolf_skills_equipped.find(&"")
	if free == -1 and wolf_skills_equipped.size() < wolf_skill_slots():
		wolf_skills_equipped.append(id)
	elif free != -1:
		wolf_skills_equipped[free] = id
	Events.wolf_skills_changed.emit()

func unlock_all_wolf_skills() -> void:
	for id in WOLF_SKILLS:
		unlock_wolf_skill(id)

func set_wolf_extra_slot(value: bool) -> void:
	wolf_extra_slot = value
	Events.wolf_skills_changed.emit()

## Põe a skill no slot. Se ela já estava em outro slot, os dois trocam
func equip_wolf_skill(slot: int, id: StringName) -> void:
	if slot < 0 or slot >= wolf_skill_slots() or not id in wolf_skills_unlocked:
		return
	while wolf_skills_equipped.size() < wolf_skill_slots():
		wolf_skills_equipped.append(&"")
	var previous := wolf_skills_equipped.find(id)
	if previous == slot:
		return
	if previous != -1:
		wolf_skills_equipped[previous] = wolf_skills_equipped[slot]
	wolf_skills_equipped[slot] = id
	Events.wolf_skills_changed.emit()

func save_checkpoint(chunk_path: String, position: Vector2, weapons: Array[PackedScene]) -> void:
	checkpoint_chunk = chunk_path
	checkpoint_position = position
	checkpoint_weapons = weapons

# armas ganhas valem na hora, sem mover o checkpoint: o baú que deu a arma não volta
func save_weapons(weapons: Array[PackedScene]) -> void:
	checkpoint_weapons = weapons

# continua depois do game over: recarrega o mundo mantendo o progresso.
# Volta pro ponto do último checkpoint (ou pro PlayerSpawnPoint da chunk inicial)
func respawn() -> void:
	_with_main(func(main: Main): main.start_world())

# nova partida, a partir do tutorial (o pause pula a abertura)
func restart(skip_cutscene := true) -> void:
	if not get_tree().current_scene is Main:
		new_run() # sem Main o start_game não roda, então zera aqui
	_with_main(func(main: Main): main.start_game(not skip_cutscene))

func go_to_menu() -> void:
	_with_main(func(main: Main): main.show_menu(), true)

# boss derrotado: a demonstração acaba (cutscene final e depois o menu)
func finish_demo() -> void:
	_with_main(func(main: Main): main.show_ending(), true)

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
