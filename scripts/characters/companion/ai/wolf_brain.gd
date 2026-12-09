extends Node
class_name WolfBrain

# IA autônoma do lobo em combate (Utility AI, PLAN E9). Filho do Companion, como o
# WolfCommandController. O Companion chama think()/act() (chama pra baixo); as ações
# (WolfAction, resources/wolf_ai/) mexem no lobo pela API "ai_*" dele.
#
# Quando age: só com o lobo livre (FOLLOW, ou mordendo por conta própria) e em combate.
# Menu aberto, ordem de ataque, HOLD, stun e morte deixam a IA parada. Fora de combate o
# lobo só segue o jogador, como sempre. A IA não gasta Vínculo e não usa skills.
#
# Decisão: a cada decision_interval cada ação dá uma nota (0 = não dá) e a maior vence.
# A ação atual ganha commitment_bonus pra não trocar a cada decisão.
# Percepção: inimigos em alerta (grupo "enemy") e os avisos de ataque (telegraph) que os
# inimigos mandam pelo Events (dados, não nós).

# ==============================================================================
# AJUSTES (editáveis no Inspector)
# ==============================================================================
## Liga a IA. Desligada, em combate o lobo só segue o jogador (como antes da IA)
@export var enabled: bool = true
## Ações que a IA pode escolher (cada uma um .tres em resources/wolf_ai/)
@export var actions: Array[WolfAction] = []
## De quanto em quanto tempo (s) as notas são recalculadas
@export var decision_interval: float = 0.2
## Bônus da ação que já está rodando (evita ficar trocando)
@export var commitment_bonus: float = 0.15

@export_group("Coleira (tela)")
## Em combate a coleira limita o lobo (as ações não levam ele pra fora da tela).
## Desligada: em combate o lobo vai aonde a luta estiver; só o C ou o fim do combate trazem ele de volta
@export var combat_leash: bool = false
## O lobo fica dentro de um retângulo em volta do jogador: esta fração da área visível
## da câmera (1 = a tela inteira). A câmera tem que continuar mostrando o lobo
@export_range(0.2, 1.0) var leash_screen_fraction: float = 0.8

@export_group("Chamar (C)")
## Depois do C o lobo volta pro jogador; ao chegar perto, fica com ele por tanto tempo (s)
## antes de voltar a agir sozinho
@export var recall_hold_time: float = 3.0
## "Chegou perto" do jogador: distância (px) dos pés
@export var recall_arrive_distance: float = 180.0

@export_group("Alcance")
## Inimigo que o lobo não alcança andando pela malha (ilha cercada de água, outro lado de um
## penhasco) fica fora das mordidas, do flanco e do foco. Folga entre o fim do caminho e o inimigo
@export var reach_tolerance: float = 60.0
## Quanto tempo (s) a resposta "alcança?" vale antes de recalcular o caminho
@export var reach_cache_time: float = 0.6
@export_group("Debug")
## Mostra a ação atual e as notas sobre o lobo (só em build de debug)
@export var show_debug: bool = false
@export_group("")

# ==============================================================================
# ESTADO
# ==============================================================================
enum Recall { NONE, RETURNING, STAYING }

var wolf: Companion
var player: Character
var current: WolfAction
var scores := {} # WolfAction -> última nota (overlay de debug)
var threats := {} # enemy_id -> {"from", "to", "radius", "hit_time"} (avisos de ataque ativos)
var clock := 0.0 # tempo de jogo desde o início (as ações marcam cooldowns com isso)
var recall_state: Recall = Recall.NONE
## Inimigo que o lobo escolheu pra lutar (a Morder marca). Entre uma mordida e outra o
## lobo fica perto dele em vez de voltar pro jogador (ver HoldFightAction)
var focus_target: Enemy
var _recall_timer := 0.0
var _decision_timer := 0.0
var _debug_label: Label
var _reach_cache := {} # instance_id do inimigo -> [alcança, clock de quando expira]

# ==============================================================================
# CICLO DE VIDA
# ==============================================================================
func _ready() -> void:
	wolf = get_parent() as Companion
	# cada lobo tem a sua cópia das ações (elas guardam estado, ex: cooldown)
	var own: Array[WolfAction] = []
	for action in actions:
		if action:
			own.append(action.duplicate(true) as WolfAction)
	actions = own
	Events.enemy_attack_telegraphed.connect(_on_attack_telegraphed)
	Events.enemy_attack_telegraphed_path.connect(_on_attack_telegraphed_path)
	Events.enemy_attack_ended.connect(_on_attack_ended)
	if show_debug and OS.is_debug_build():
		_create_debug_label()

# ==============================================================================
# API (o Companion chama)
# ==============================================================================
## A IA está no controle agora (o Companion chama think/act só quando true)
func is_active() -> bool:
	if not enabled or not is_instance_valid(wolf) or wolf.state == Companion.State.DEAD:
		return false
	if not _find_player():
		return false
	var free := wolf.state == Companion.State.FOLLOW or wolf.is_ai_attacking()
	return free and wolf.in_combat()

## Decide (a cada decision_interval) e avança o relógio. Chamado todo frame de física com a IA ativa
func think(delta: float) -> void:
	clock += delta
	_expire_threats()
	_update_recall(delta)
	_decision_timer -= delta
	if _decision_timer <= 0.0 or current == null or _urgent_wants_in():
		_decision_timer = decision_interval
		_decide()
	_update_debug_label()

## Executa a ação atual (move o lobo). Chamado no estado FOLLOW, depois do think()
func act(delta: float) -> void:
	if current == null:
		wolf.ai_move_to(wolf_feet()) # nenhuma ação: espera parado (seguir o jogador é o C)
		return
	if not current.update(self, delta):
		current.stop(self)
		current = null
		_decision_timer = 0.0 # escolhe outra já no próximo frame
		wolf.ai_move_to(wolf_feet())

## Para tudo (menu abriu, ordem de ataque, combate acabou, morte)
func interrupt() -> void:
	if current:
		current.stop(self)
	current = null
	focus_target = null # o jogador assumiu (ou a luta acabou): escolhe de novo depois
	_decision_timer = 0.0
	_update_debug_label()

## C (wolf_recall): volta pro jogador e fica com ele recall_hold_time antes de agir de novo
func force_recall() -> void:
	recall_state = Recall.RETURNING
	_recall_timer = 0.0
	focus_target = null
	if current and current.can_interrupt(self):
		interrupt()

# ==============================================================================
# DECISÃO
# ==============================================================================
# alguma ação urgente (que não é a atual) quer entrar agora
func _urgent_wants_in() -> bool:
	for action in actions:
		if action.urgent and action != current and action.score(self) > 0.0:
			return true
	return false

func _decide() -> void:
	if current and not current.can_interrupt(self):
		return
	var best: WolfAction = null
	var best_score := 0.0
	for action in actions:
		var s := action.score(self)
		if action == current and s > 0.0:
			s += commitment_bonus
		scores[action] = s
		if s > best_score:
			best_score = s
			best = action
	if best == current:
		return
	if current:
		current.stop(self)
	current = best
	if current:
		current.start(self)

# ==============================================================================
# PERCEPÇÃO (as ações usam)
# ==============================================================================
func _find_player() -> bool:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Character
	return is_instance_valid(player) and player.health.health > 0

## Pés do lobo / do jogador (é o que anda na malha e o que conta pra perto/longe)
func wolf_feet() -> Vector2:
	return wolf._nav_anchor.global_position

func player_feet() -> Vector2:
	return wolf._feet_of(player)

func feet_of(node: Node2D) -> Vector2:
	return wolf._feet_of(node)

## Inimigos em alerta e vivos (o lobo só se importa com quem está em combate)
func alert_enemies() -> Array[Enemy]:
	var list: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		if enemy.state == Enemy.State.IDLE or enemy.state == Enemy.State.DEAD or enemy.health.health <= 0:
			continue
		list.append(enemy)
	return list

## Os em alerta que o lobo alcança andando (ver can_reach)
func reachable_enemies() -> Array[Enemy]:
	var list: Array[Enemy] = []
	for enemy in alert_enemies():
		if can_reach(enemy):
			list.append(enemy)
	return list

## true se existe caminho na malha do lobo até o inimigo. Sem malha pronta, assume que sim
func can_reach(enemy: Enemy) -> bool:
	if not wolf._nav_ready():
		return true
	var id := enemy.get_instance_id()
	var cached: Array = _reach_cache.get(id, [])
	if not cached.is_empty() and clock < cached[1]:
		return cached[0]
	var map := wolf.nav_agent.get_navigation_map()
	var target := feet_of(enemy)
	var goal := NavigationServer2D.map_get_closest_point(map, target)
	var ok := goal.distance_to(target) <= reach_tolerance
	if ok:
		var path := NavigationServer2D.map_get_path(map, wolf_feet(), goal, true)
		ok = not path.is_empty() and path[path.size() - 1].distance_to(goal) <= reach_tolerance
	_reach_cache[id] = [ok, clock + reach_cache_time]
	return ok

## O alvo escolhido ainda vale: vivo, em alerta, não congelado e dentro da coleira.
## Senão é esquecido
func has_focus() -> bool:
	if focus_target == null:
		return false
	var valid := is_instance_valid(focus_target) and not focus_target.is_queued_for_deletion() \
		and focus_target.health.health > 0 \
		and focus_target.state != Enemy.State.IDLE and focus_target.state != Enemy.State.DEAD \
		and focus_target.state != Enemy.State.FREEZE \
		and leash_ratio(feet_of(focus_target)) <= 1.0 \
		and can_reach(focus_target)
	if not valid:
		focus_target = null
	return valid

func health_ratio(character: Character) -> float:
	return float(character.health.health) / maxf(1.0, float(character.health.max_health))

## Meia-largura e meia-altura da coleira: a área visível da câmera × leash_screen_fraction
func leash_extents() -> Vector2:
	var viewport := get_viewport()
	var camera := viewport.get_camera_2d()
	var zoom := camera.zoom if camera else Vector2.ONE
	return viewport.get_visible_rect().size / zoom * 0.5 * leash_screen_fraction

## Quão perto da borda da coleira o ponto está (0 = no jogador, 1 = na borda, >1 = fora)
func leash_ratio(point: Vector2) -> float:
	if not combat_leash:
		return 0.0 # coleira desligada: tudo "perto do jogador"
	var ext := leash_extents()
	var offset := (point - player_feet()).abs()
	return maxf(offset.x / ext.x, offset.y / ext.y)

## Traz o ponto pra dentro da coleira (margin < 1 deixa uma folga da borda)
func clamp_to_leash(point: Vector2, margin := 0.9) -> Vector2:
	if not combat_leash:
		return point
	var ext := leash_extents() * margin
	var center := player_feet()
	return Vector2(clampf(point.x, center.x - ext.x, center.x + ext.x), clampf(point.y, center.y - ext.y, center.y + ext.y))

## Ponto da malha mais próximo (null se a malha não está pronta ou o ponto cai longe dela)
func nav_point(point: Vector2, tolerance := 60.0) -> Variant:
	if not wolf._nav_ready():
		return null
	var closest := NavigationServer2D.map_get_closest_point(wolf.nav_agent.get_navigation_map(), point)
	return closest if closest.distance_to(point) <= tolerance else null

## Ameaças (avisos de ataque) que pegam o ponto: lista de {from, to, radius, hit_time}.
## Ameaça em caminho (ricochete): from/to é o trecho que pega o ponto
func threats_at(point: Vector2, margin := 0.0) -> Array:
	var hits := []
	for threat in threats.values():
		var points: PackedVector2Array = threat.get("points", PackedVector2Array())
		if points.is_empty():
			if _distance_to_segment(point, threat["from"], threat["to"]) <= threat["radius"] + margin:
				hits.append(threat)
			continue
		for i in points.size() - 1:
			if _distance_to_segment(point, points[i], points[i + 1]) <= threat["radius"] + margin:
				hits.append({"from": points[i], "to": points[i + 1], "radius": threat["radius"], "hit_time": threat["hit_time"]})
				break
	return hits

func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

# ==============================================================================
# AVISOS DE ATAQUE (Events, TDD: telegraph padronizado no Enemy)
# ==============================================================================
func _on_attack_telegraphed(enemy_id: int, from: Vector2, to: Vector2, radius: float, delay: float) -> void:
	threats[enemy_id] = {"from": from, "to": to, "radius": radius, "hit_time": clock + delay}

func _on_attack_telegraphed_path(enemy_id: int, points: PackedVector2Array, radius: float, delay: float) -> void:
	if points.size() < 2:
		return
	threats[enemy_id] = {"from": points[0], "to": points[points.size() - 1], "points": points, "radius": radius, "hit_time": clock + delay}

func _on_attack_ended(enemy_id: int) -> void:
	threats.erase(enemy_id)

# segurança: um aviso que nunca teve fim (inimigo removido sem avisar) some sozinho
func _expire_threats() -> void:
	for id in threats.keys():
		if clock > threats[id]["hit_time"] + 1.0:
			threats.erase(id)

# ==============================================================================
# CHAMAR (C)
# ==============================================================================
func _update_recall(delta: float) -> void:
	match recall_state:
		Recall.RETURNING:
			if wolf_feet().distance_to(player_feet()) <= recall_arrive_distance:
				recall_state = Recall.STAYING
				_recall_timer = recall_hold_time
		Recall.STAYING:
			_recall_timer -= delta
			if _recall_timer <= 0.0:
				recall_state = Recall.NONE

## true enquanto o C ainda manda o lobo ficar com o jogador
func recall_active() -> bool:
	return recall_state != Recall.NONE

## o combate acabou: o C não vale mais pro próximo
func reset_recall() -> void:
	recall_state = Recall.NONE

# ==============================================================================
# DEBUG
# ==============================================================================
## Liga o overlay (World, grupo "Testes": show_wolf_ai_debug)
func enable_debug() -> void:
	show_debug = true
	if _debug_label == null and OS.is_debug_build():
		_create_debug_label()

func _create_debug_label() -> void:
	_debug_label = Label.new()
	_debug_label.name = "AIDebug"
	_debug_label.z_index = 20
	_debug_label.position = Vector2(-90, -170)
	_debug_label.add_theme_font_size_override("font_size", 14)
	_debug_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug_label.add_theme_constant_override("outline_size", 4)
	wolf.add_child.call_deferred(_debug_label)

func _update_debug_label() -> void:
	if _debug_label == null:
		return
	var lines := ["IA: " + (current.display_name if current else "-")]
	if recall_active():
		lines.append("chamado (C)")
	for action in actions:
		lines.append("%s %.2f" % [action.display_name, scores.get(action, 0.0)])
	_debug_label.text = "\n".join(lines)
