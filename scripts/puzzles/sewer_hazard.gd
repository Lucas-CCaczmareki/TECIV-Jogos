extends Area2D
class_name SewerHazard

# Canal de esgoto (puzzle 1). Área de morte instantânea, com duas exceções (TDD 11):
#   1. jogador no ar durante a esquiva  (player.airborne)
#   2. jogador sobre uma plataforma móvel ou beirada fixa (grupo "sewer_platforms")
# Morrer aqui NÃO é game over: o jogador volta ao `respawn_point`, o começo do desafio.
# O lobo segue a mesma regra (esquiva no ar ou plataforma) e também volta ao começo; ele não
# reinicia o puzzle (companion_fell). A IA dele nem entra: o canal é obstáculo na malha.
#
# A checagem é por frame (não por body_entered) porque o jogador pode entrar no
# canal no ar e aterrissar na água quando a janela do airborne acaba.
# Sem colisão física: é só uma Area2D (mask = layers do player, do lobo e dos inimigos).
# Inimigo (ex.: sniper numa plataforma) que cai na água morre na hora, sem drop.

signal player_fell(body: Node2D)
signal companion_fell(body: Node2D)

## Marker2D no começo do desafio (lado de onde o jogador parte)
@export var respawn_point: Marker2D
## Outros pontos de volta: quem cai volta pro mais perto, entre estes e o respawn_point
## (ex.: as ilhas da Chunk2, que dá pra começar a pular de mais de uma beirada)
@export var extra_respawn_points: Array[Marker2D] = []
@export var hazard_enabled := true
@export var fill_color := Color(0.25, 0.55, 0.2, 0.45) # placeholder do visual
## Som de cair na água (E13)
@export var splash_sfx: SoundFx = preload("res://resources/sfx/splash.tres")
func _ready() -> void:
	if respawn_point == null:
		push_error("SewerHazard '%s' precisa de respawn_point." % name)
	if hazard_enabled:
		add_to_group("nav_obstacle") # a Chunk tira o canal da malha (a IA do lobo desvia)
	queue_redraw()

func _physics_process(_delta: float) -> void:
	if not hazard_enabled or respawn_point == null:
		return
	for body in get_overlapping_bodies():
		if not (body.is_in_group("player") or body.is_in_group("companion") or body.is_in_group("enemy")):
			continue
		if _area_has_point(self, _feet_position(body)) and not _is_safe(body):
			if body.is_in_group("enemy"):
				_drown_enemy(body)
			elif body.is_in_group("companion"):
				_send_companion_back(body)
			else:
				_send_back(body)

# Tudo é decidido pelo centro dos pés: encostar só a borda da colisão não conta.
func _feet_position(body: Node2D) -> Vector2:
	var feet := body.get_node_or_null("FeetShape") as Node2D
	return feet.global_position if feet else body.global_position

func _area_has_point(area: Node, point: Vector2) -> bool:
	for child in area.get_children():
		var shape_node := child as CollisionShape2D
		if shape_node and not shape_node.disabled and shape_node.shape is RectangleShape2D:
			if shape_node.shape.get_rect().has_point(shape_node.to_local(point)):
				return true
	return false

# O grupo "sewer_platforms" aceita dois tipos de nó:
#   - com carries(body), como a MovingPlatform
#   - Area2D sem script com shapes retangulares (beiradas fixas)
func _is_safe(body: Node2D) -> bool:
	if body.get("airborne") == true:
		return true
	for platform in get_tree().get_nodes_in_group("sewer_platforms"):
		if platform.has_method("carries"):
			if platform.carries(body):
				return true
		elif _area_has_point(platform, _feet_position(body)):
			return true
	return false

# ponto de volta mais perto de onde o corpo caiu
func _respawn_for(body: Node2D) -> Vector2:
	var from := _feet_position(body)
	var best := respawn_point.global_position
	for point in extra_respawn_points:
		if point and from.distance_squared_to(point.global_position) < from.distance_squared_to(best):
			best = point.global_position
	return best

func _send_back(body: Node2D) -> void:
	# encerra uma esquiva em andamento, senão ela empurra o jogador de volta pra água
	if body.get("is_dodging") == true and body.has_method("_end_dodge"):
		body.call("_end_dodge")
	Audio.play_2d(splash_sfx, _feet_position(body))
	body.global_position = _respawn_for(body)
	if "velocity" in body:
		body.velocity = Vector2.ZERO
	if "move_velocity" in body:
		body.move_velocity = Vector2.ZERO
	player_fell.emit(body)

func _drown_enemy(enemy: Node2D) -> void:
	var health = enemy.get("health")
	if health == null or health.health <= 0:
		return
	Audio.play_2d(splash_sfx, _feet_position(enemy))
	enemy.set("drop_table", null) # caiu sozinho: não dropa
	health.take_damage(health.health + 100000) # passa por cima de escudo

# o lobo volta pro começo do desafio, num ponto seguro perto do respawn_point
func _send_companion_back(wolf: Node2D) -> void:
	Audio.play_2d(splash_sfx, _feet_position(wolf))
	var point := _respawn_for(wolf)
	if wolf.has_method("fall_to"):
		wolf.call("fall_to", point)
	else:
		wolf.global_position = point
	companion_fell.emit(wolf)

# PLACEHOLDER visual: pinta o shape retangular até existir o tile do esgoto
func _draw() -> void:
	if not hazard_enabled:
		return
	for child in get_children():
		var shape_node := child as CollisionShape2D
		if shape_node and shape_node.shape is RectangleShape2D:
			var size: Vector2 = shape_node.shape.size
			draw_rect(Rect2(shape_node.position - size / 2.0, size), fill_color)
