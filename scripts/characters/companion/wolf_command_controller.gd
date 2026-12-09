extends Node
class_name WolfCommandController

# Menu de comandos do lobo (TDD 08). Filho do Companion.
#
# Q abre: o tempo desacelera, o jogador fica travado e passa a controlar o lobo com WASD.
# Clique esquerdo: o lobo vai até o inimigo/alavanca sob o cursor e golpeia (gasta Vínculo).
# Cliques durante um ataque entram numa fila (cada um já paga o seu Vínculo): o lobo ataca na
# ordem dos cliques. Botão direito (fora da mira), C ou um stun limpam a fila e devolvem o
# Vínculo dos que não aconteceram; alvo que morre antes da vez é pulado e devolve.
# Fechar o menu NÃO limpa a fila: o lobo termina as ordens (em tempo normal) e só depois volta
# ao que fazia (seguir/IA). Skills de destino (Atrair) entram na mesma fila, mas só rodam com o
# menu fechado: enquanto ele está aberto, a ordem espera na frente e tudo depois dela também.
# 1/2/3: skills equipadas (WolfSkill). Skills com alvo entram em mira: clique esquerdo ou a mesma
# tecla confirma, botão direito (wolf_cancel) cancela sem custo. O Vínculo só sai na confirmação.
# O "relógio" é o Vínculo: ficar no menu gasta, andar gasta mais e correr mais ainda.
# Fecha quando o Vínculo acaba, por Q de novo, por C (chamar) ou pelo close() (botão "Encerrar").
# Ao fechar: se o lobo foi movido, fica parado onde foi deixado (HOLD, só fora de combate);
# senão, mantém o que fazia. C fora do menu chama o lobo de volta (FOLLOW), sem custo.
#
# Os gastos e a câmera usam tempo real: delta / Engine.time_scale.

signal opened
signal closed
signal open_failed # Vínculo insuficiente (a HUD pode dar um aviso)
signal action_failed(message: String) # ordem recusada no menu (ex: falta Vínculo pro ataque)
signal skill_used(index: int)
signal aim_started(index: int, max_range: float)
signal aim_ended
signal aim_target_changed(valid: bool) # cursor sobre um alvo válido da mira (a HUD troca a mira)
## Dados pra HUD contextual (só emite quando muda). Chaves:
##   slots: Array[String] motivo de cada skill equipada estar indisponível ("" = pode)
##   hints: Array[Dictionary] {"action": StringName, "label": String, "enabled": bool} sob o cursor
##   hover_cost: float custo do que o clique faria agora (prévia na barra; 0 = nada)
signal context_changed(context: Dictionary)

@export_group("Vínculo")
## Vínculo mínimo pra abrir o menu
@export var min_bond_to_open: float = 20.0
## Gasto por segundo (real) só de ficar no menu
@export var idle_drain: float = 6.0
## Gasto extra por segundo (real) enquanto o lobo anda
@export var move_drain: float = 14.0
## Multiplica o gasto de andar quando o lobo corre (sprint)
@export var run_drain_mult: float = 2.0
@export_group("")

@export_range(0.05, 1.0, 0.05) var slow_time_scale: float = 0.25
@export var camera_follows_wolf := true

const SKILL_ACTIONS: Array[StringName] = [&"skill_1", &"skill_2", &"skill_3"]
# o que o clique pode mirar: hurtbox dos inimigos e objetos interativos (alavanca)
const TARGET_MASK := 2048 | 256 # enemy_hurtbox, interactable
const TARGET_PICK_RADIUS := 28.0 # tolerância do clique (px do mundo)

var is_open := false
var aiming_index := -1 # skill em modo de mira (-1 = nenhuma)
var _aim_indicator: WolfAimIndicator
var _aim_valid := false
var _hover_indicator: WolfAimIndicator # destaque do alvo sob o cursor fora da mira
var _context := {}
var _context_timer := 0.0
# fila de ordens: {"has_target", "target", "point", "cost", "skill"} (skill != null: skill de
# destino, ex: Atrair). O Vínculo de cada uma já foi cobrado
var _attack_queue: Array[Dictionary] = []
## Menu fechado e o lobo ainda cumprindo a fila
var executing := false
var _current_attack := {} # ordem em andamento (só pros números sobre os alvos)
var _queue_markers: WolfAttackQueueMarkers
const CONTEXT_INTERVAL := 0.08 # s reais entre atualizações do contexto

var _player: Character
var _camera: Camera2D
var _camera_rest_position := Vector2.ZERO
var _camera_smoothing_speed := 0.0

@onready var wolf: Companion = get_parent()

func _ready() -> void:
	# o _ready do filho roda antes do pai: os @onready do lobo (health) ainda não existem
	wolf.ready.connect(func(): wolf.health.died.connect(_on_wolf_died), CONNECT_ONE_SHOT)
	wolf.attack_finished.connect(_on_attack_finished)

func _exit_tree() -> void:
	close() # nunca deixa o jogo em câmera lenta
	_stop_executing(false)

func _on_wolf_died() -> void:
	close()
	_stop_executing(false)

# _unhandled_input: pause e inventário pausam a árvore e já recebem o input antes.
# Os botões da HUD do menu consomem o clique antes de chegar aqui
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("wolf_menu"):
		get_viewport().set_input_as_handled()
		if is_open:
			close()
		else:
			open()
	elif event.is_action_pressed("wolf_recall"):
		get_viewport().set_input_as_handled()
		recall()
	elif is_open and event.is_action_pressed("wolf_cancel"):
		get_viewport().set_input_as_handled()
		if aiming_index >= 0:
			cancel_aim()
		else:
			clear_attack_queue()
	elif is_open and event.is_action_pressed("dodge"):
		get_viewport().set_input_as_handled()
		dodge()
	elif is_open and event.is_action_pressed("fire"):
		get_viewport().set_input_as_handled()
		if aiming_index >= 0:
			confirm_aim(wolf.get_global_mouse_position())
		else:
			attack_at(wolf.get_global_mouse_position())
	elif is_open:
		for i in SKILL_ACTIONS.size():
			if event.is_action_pressed(SKILL_ACTIONS[i]):
				get_viewport().set_input_as_handled()
				use_skill(i)
				return

func _process(delta: float) -> void:
	if not is_open:
		return
	var real_delta := delta / Engine.time_scale
	var rate := idle_drain
	if wolf.is_moving():
		rate += move_drain * (run_drain_mult if wolf.is_running else 1.0)
	if not wolf.stamina.drain(rate, real_delta):
		close() # acabou o Vínculo
		return
	if _camera != null and is_instance_valid(_player):
		_camera.position = _camera_rest_position + _player.to_local(wolf.global_position)
	if aiming_index >= 0:
		_update_aim()
	_context_timer -= real_delta
	if _context_timer <= 0.0:
		_context_timer = CONTEXT_INTERVAL
		_update_context()

# ==============================================================================
# API (a HUD do menu chama estas também)
# ==============================================================================
func can_open() -> bool:
	if is_open or wolf.state == Companion.State.DEAD:
		return false
	_player = get_tree().get_first_node_in_group("player") as Character
	if _player == null or _player.health.health <= 0:
		return false
	return wolf.stamina.stamina >= min_bond_to_open

func open() -> void:
	if is_open:
		return
	if not can_open():
		open_failed.emit()
		return
	is_open = true
	Audio.play_ui(Audio.wolf_menu_open)
	var resuming := executing # reabriu com a fila rodando: a fila continua dentro do menu
	_set_executing(false)

	Engine.time_scale = slow_time_scale
	_player.call("set_can_move", false)
	wolf.stamina.regen_paused = true # o Vínculo só volta a regenerar depois (é a recarga do menu)
	wolf.start_command()
	_follow_wolf_with_camera()

	if not _player.health.died.is_connected(close):
		_player.health.died.connect(close)
	_hover_indicator = WolfAimIndicator.new()
	_hover_indicator.show_line = false
	wolf.get_parent().add_child(_hover_indicator)
	if not resuming or not is_instance_valid(_queue_markers):
		_free_markers()
		_queue_markers = WolfAttackQueueMarkers.new()
		wolf.get_parent().add_child(_queue_markers)
	_update_queue_markers()
	_context = {}
	_context_timer = 0.0
	opened.emit()
	Events.wolf_menu_opened.emit()

func close() -> void:
	if not is_open:
		return
	is_open = false
	Audio.play_ui(Audio.wolf_menu_close)
	cancel_aim()
	if is_instance_valid(_hover_indicator):
		_hover_indicator.queue_free()
	_hover_indicator = null

	Engine.time_scale = 1.0
	if is_instance_valid(_player):
		_player.call("set_can_move", true)
	wolf.stamina.regen_paused = false
	_restore_camera()
	# sobrou fila (ou um ataque em andamento): o lobo cumpre fora do menu; senão volta ao normal
	var busy := wolf.state == Companion.State.ATTACK or not _attack_queue.is_empty()
	if busy and wolf.state != Companion.State.DEAD:
		_set_executing(true)
		if wolf.state == Companion.State.COMMANDED:
			_next_order() # a frente da fila esperava o menu fechar (Atrair)
	else:
		_finish_orders()

	# recarga do menu: até ter Vínculo pra abrir de novo
	wolf.command_cooldown_started.emit(wolf.stamina.time_until(min_bond_to_open))
	closed.emit()
	Events.wolf_menu_closed.emit()

# C: dentro do menu, encerra e o lobo volta a seguir; fora, só chama de volta.
# Sem caminho até o jogador (outro lado do esgoto, porta fechada...), o lobo teleporta
func recall() -> void:
	if is_open:
		close()
	_stop_executing(true)
	wolf.recall()

# Espaço no menu: o lobo esquiva na direção do WASD (parado: pra onde olha). Gasta Vínculo
func dodge() -> void:
	if not is_open or wolf.state != Companion.State.COMMANDED or wolf.is_dodging:
		return
	if wolf.stamina.stamina < wolf.dodge_cost:
		action_failed.emit("Vínculo insuficiente")
		return
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if wolf.dodge(direction):
		wolf.stamina.spend(wolf.dodge_cost)

# clique no menu: ataca o alvo sob o cursor (ou golpeia na direção do clique).
# Durante um ataque, o clique entra na fila e é executado depois, na ordem
func attack_at(point: Vector2) -> void:
	if not is_open:
		return
	var attacking := wolf.state == Companion.State.ATTACK
	if not attacking and wolf.state != Companion.State.COMMANDED:
		return
	if not wolf.stamina.spend(wolf.attack_cost):
		action_failed.emit("Vínculo insuficiente")
		return
	var target := target_at(point)
	var order := {"has_target": target != null, "target": target, "point": point, "cost": wolf.attack_cost, "skill": null}
	# atacando, ou com uma ordem esperando o menu fechar (Atrair): vai pro fim da fila
	if attacking or not _attack_queue.is_empty():
		_attack_queue.append(order)
	else:
		_start_order(order)
	_update_queue_markers()

## Limpa as ordens enfileiradas e devolve o Vínculo delas (a ordem em andamento continua)
func clear_attack_queue() -> void:
	for order in _attack_queue:
		wolf.stamina.refund(order["cost"])
	_attack_queue.clear()
	_update_queue_markers()

func attack_queue_size() -> int:
	return _attack_queue.size()

func _start_order(order: Dictionary) -> void:
	_current_attack = order
	var started := false
	var skill: WolfSkill = order["skill"]
	if skill:
		# skill de destino (Atrair): efeito onde o lobo está agora (uivo) e corre até o ponto
		started = wolf.order_move(order["point"]) and skill.use(wolf, null)
	else:
		started = wolf.order_attack(order["target"], order["point"])
	if not started:
		_current_attack = {}
		wolf.stamina.refund(order["cost"])

# o lobo terminou uma ordem: segue pra próxima da fila (interrompido por stun: a fila cai)
func _on_attack_finished(interrupted: bool) -> void:
	_current_attack = {}
	if interrupted:
		clear_attack_queue()
	else:
		_next_order()
	if executing and _current_attack.is_empty():
		_finish_orders() # fila acabou (ou caiu) fora do menu: o lobo volta ao normal
	_update_queue_markers()

# começa a próxima ordem que puder (com o menu aberto, skill de destino espera na frente)
func _next_order() -> void:
	while not _attack_queue.is_empty():
		var order: Dictionary = _attack_queue.front()
		if order["skill"] != null and is_open:
			break # Atrair só depois de fechar o menu (e o que vem depois espera junto)
		_attack_queue.pop_front()
		if order["has_target"] and not _alive(order["target"]):
			wolf.stamina.refund(order["cost"]) # alvo morreu antes da vez: pula e devolve
			continue
		_start_order(order)
		if not _current_attack.is_empty():
			break
	_update_queue_markers()

func _set_executing(value: bool) -> void:
	executing = value
	wolf.executing_orders = value

# a fila acabou com o menu fechado (ou nunca teve): o lobo volta a seguir/parar e a IA volta
func _finish_orders() -> void:
	_set_executing(false)
	_current_attack = {}
	_free_markers()
	wolf.end_command()

## Cancela a fila que roda fora do menu (C, morte). refund: devolve o Vínculo do que não rodou
func _stop_executing(refund: bool) -> void:
	if not executing:
		return
	if refund:
		clear_attack_queue()
	else:
		_attack_queue.clear()
	_finish_orders()

func _free_markers() -> void:
	if is_instance_valid(_queue_markers):
		_queue_markers.queue_free()
	_queue_markers = null

func _alive(target: Variant) -> bool:
	if not is_instance_valid(target):
		return false
	var health = target.get("health")
	if health == null:
		return true
	if health is Object:
		return health.health > 0
	if health is int or health is float:
		return health > 0
	return false

func _update_queue_markers() -> void:
	if not is_instance_valid(_queue_markers):
		return
	var orders: Array[Dictionary] = []
	if not _current_attack.is_empty():
		orders.append(_current_attack)
	orders.append_array(_attack_queue)
	_queue_markers.set_orders(orders)

## Inimigo (dono da hurtbox) ou objeto interativo sob o ponto; null se não houver.
## Pública: a HUD contextual usa pra saber o que está sob o cursor
func target_at(point: Vector2) -> Node2D:
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = TARGET_PICK_RADIUS
	query.shape = circle
	query.transform = Transform2D(0.0, point)
	query.collision_mask = TARGET_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var best: Node2D = null
	var best_distance := INF
	for hit in wolf.get_world_2d().direct_space_state.intersect_shape(query, 16):
		var area := hit["collider"] as Area2D
		if area == null:
			continue
		# hurtbox: o alvo é o personagem dono; alavanca/interativo: a própria área
		var target: Node2D = area.get_parent() if area is Hurtbox else area
		if not target.has_method("take_damage") and not area.has_method("take_damage"):
			continue
		var distance := point.distance_squared_to(target.global_position)
		if distance < best_distance:
			best_distance = distance
			best = target
	return best

# ==============================================================================
# SKILLS
# ==============================================================================
## Tecla 1/2/3 ou botão da HUD. Na skill que já está em mira, confirma no cursor
func use_skill(index: int) -> void:
	if not is_open:
		return
	var skill := wolf.get_skill(index)
	if skill == null:
		return
	# skills de destino entram na fila: dá pra mirar com o lobo atacando
	var free := wolf.state == Companion.State.COMMANDED
	if not free and not (skill.aims_point and wolf.state == Companion.State.ATTACK):
		return
	if aiming_index == index:
		confirm_aim(wolf.get_global_mouse_position())
		return
	cancel_aim() # trocou de skill no meio da mira
	if wolf.stamina.stamina < skill.cost:
		action_failed.emit("Vínculo insuficiente")
		return
	if skill.needs_target or skill.aims_point:
		aiming_index = index
		_aim_indicator = WolfAimIndicator.new()
		_aim_indicator.max_range = skill.max_range
		_aim_indicator.point_mode = skill.aims_point
		_aim_indicator.area_radius = skill.area_radius()
		wolf.get_parent().add_child(_aim_indicator)
		_aim_valid = false
		_update_aim()
		aim_started.emit(index, skill.max_range)
		return
	_execute(index, null)

func confirm_aim(point: Vector2) -> void:
	if aiming_index < 0:
		return
	var skill := wolf.get_skill(aiming_index)
	if skill.aims_point:
		_confirm_point(point)
		return
	var target := skill.pick_target(wolf, target_at(point))
	var reason := skill.check_use(wolf, target)
	if reason != "":
		action_failed.emit(reason) # continua mirando: o jogador tenta de novo ou cancela
		return
	var index := aiming_index
	cancel_aim()
	_execute(index, target)

# skill de destino: valida o ponto, cobra e põe na fila (roda depois de fechar o menu)
func _confirm_point(point: Vector2) -> void:
	var skill := wolf.get_skill(aiming_index)
	var dest = skill.pick_point(wolf, point)
	if dest == null:
		action_failed.emit(skill.check_point(wolf, point)) # continua mirando
		return
	if not wolf.stamina.spend(skill.cost):
		action_failed.emit("Vínculo insuficiente")
		return
	var index := aiming_index
	cancel_aim()
	_attack_queue.append({"has_target": false, "target": null, "point": dest, "cost": skill.cost, "skill": skill})
	_update_queue_markers()
	skill_used.emit(index)

func cancel_aim() -> void:
	if aiming_index < 0:
		return
	aiming_index = -1
	if is_instance_valid(_aim_indicator):
		_aim_indicator.queue_free()
	_aim_indicator = null
	if _aim_valid:
		_aim_valid = false
		aim_target_changed.emit(false)
	aim_ended.emit()

## Alvo válido da mira sob point (null = nenhum). Usado pela mira e pela HUD
func aim_target_at(point: Vector2) -> Node2D:
	if aiming_index < 0:
		return null
	var skill := wolf.get_skill(aiming_index)
	var target := skill.pick_target(wolf, target_at(point))
	return target if target != null and skill.check_use(wolf, target) == "" else null

func _update_aim() -> void:
	var mouse := wolf.get_global_mouse_position()
	var skill := wolf.get_skill(aiming_index)
	if skill.aims_point:
		# destino: anel do efeito em volta do lobo, quem ele pega agora e o ponto escolhido
		var dest = skill.pick_point(wolf, mouse)
		if is_instance_valid(_aim_indicator):
			_aim_indicator.affected = skill.affected_nodes(wolf)
			_aim_indicator.update_aim(wolf.global_position, dest if dest != null else mouse, null)
			_aim_indicator.point_valid = dest != null
		if (dest != null) != _aim_valid:
			_aim_valid = dest != null
			aim_target_changed.emit(_aim_valid)
		return
	var target := aim_target_at(mouse)
	if is_instance_valid(_aim_indicator):
		_aim_indicator.update_aim(wolf.global_position, mouse, target)
	var valid := target != null
	if valid != _aim_valid:
		_aim_valid = valid
		aim_target_changed.emit(valid)

# ==============================================================================
# CONTEXTO (HUD contextual, GDD 11)
# ==============================================================================
func _update_context() -> void:
	var mouse := wolf.get_global_mouse_position()
	var bond := wolf.stamina.stamina
	var slots: Array[String] = []
	for skill in wolf.equipped_skills:
		var reason := "Sem Vínculo" if bond < skill.cost else skill.check_available(wolf)
		slots.append(reason)

	var hints: Array[Dictionary] = []
	var hover_cost := 0.0
	var hover: Node2D = null
	if aiming_index >= 0:
		hover_cost = wolf.get_skill(aiming_index).cost
		if wolf.get_skill(aiming_index).aims_point:
			hints.append({"action": &"fire", "label": "Escolher destino", "enabled": _aim_valid})
	elif wolf.state == Companion.State.COMMANDED or wolf.state == Companion.State.ATTACK:
		var attacking := wolf.state == Companion.State.ATTACK
		hover = target_at(mouse)
		if hover != null:
			hints.append({"action": &"fire", "label": "Enfileirar ataque" if attacking else "Atacar", "enabled": bond >= wolf.attack_cost})
			hover_cost = wolf.attack_cost
			for i in wolf.equipped_skills.size():
				if attacking:
					break # skills só com o lobo livre (COMMANDED)
				var skill := wolf.equipped_skills[i]
				if not skill.needs_target:
					continue
				var target := skill.pick_target(wolf, hover)
				if target != null:
					var ok := slots[i] == "" and skill.check_use(wolf, target) == ""
					hints.append({"action": SKILL_ACTIONS[i], "label": skill.display_name, "enabled": ok})
	if is_instance_valid(_hover_indicator):
		_hover_indicator.update_aim(wolf.global_position, mouse, hover)
	if aiming_index < 0 and not _attack_queue.is_empty():
		hints.append({"action": &"wolf_cancel", "label": "Limpar fila (%d)" % _attack_queue.size(), "enabled": true})

	var context := {"slots": slots, "hints": hints, "hover_cost": hover_cost}
	if context != _context:
		_context = context
		context_changed.emit(context)

func _execute(index: int, target: Node2D) -> void:
	var skill := wolf.get_skill(index)
	var reason := skill.check_use(wolf, target)
	if reason != "":
		action_failed.emit(reason)
		return
	if not wolf.stamina.spend(skill.cost):
		action_failed.emit("Vínculo insuficiente")
		return
	if not skill.use(wolf, target):
		wolf.stamina.stamina += skill.cost # não aplicou: devolve sem disparar regen delay
		wolf.stamina.stamina_changed.emit(wolf.stamina.stamina, wolf.stamina.max_stamina)
		action_failed.emit("Não foi possível usar")
		return
	skill_used.emit(index)

# ==============================================================================
# CÂMERA
# ==============================================================================
# a câmera é filha do jogador: desloca ela até o lobo e devolve ao fechar
func _follow_wolf_with_camera() -> void:
	_camera = null
	if not camera_follows_wolf:
		return
	_camera = _player.get_node_or_null("Camera2D") as Camera2D
	if _camera == null:
		return
	_camera_rest_position = _camera.position
	_camera_smoothing_speed = _camera.position_smoothing_speed
	_camera.position_smoothing_speed = _camera_smoothing_speed / slow_time_scale # suavização em tempo real

func _restore_camera() -> void:
	if _camera == null or not is_instance_valid(_camera):
		_camera = null
		return
	_camera.position = _camera_rest_position
	_camera.position_smoothing_speed = _camera_smoothing_speed
	_camera = null
