extends BossAttack

# Chuva de Escombros (GDD 05, ataque comum): círculos aparecem no chão e explodem juntos depois
# de um breve atraso. Um cai no jogador, outro no lobo (também pode ser alvo), o resto em volta
# do jogador. Fase 1: 3 círculos. Fase 2: 4. Fase 3: 5.

## Círculos por fase (fase 1, 2, 3)
@export var circles_by_phase: Array[int] = [3, 4, 5]
## Raio de cada círculo (px do mundo)
@export var radius := 130.0
## Tempo entre o círculo aparecer e explodir (s)
@export var delay := 1.1
## Até que distância do jogador caem os círculos extras (px do mundo)
@export var spread := 420.0
## Distância mínima entre os centros
@export var min_gap := 180.0
@export var damage := 35.0
@export var knockback := 350.0
## O Rei ergue os braços antes (s)
@export var windup := 0.4
## Parado depois das explosões (s)
@export var recovery := 0.5
@export var circle_color := Color(1.0, 0.45, 0.25)

var _circles: Array[DangerCircle] = []

func _perform() -> void:
	var origin := boss.global_position
	boss.telegraph(origin, origin, 0.0, windup)
	boss.windup_pose(windup)
	if not (await wait(windup)):
		return
	boss.end_telegraph()
	boss.release_pose()

	for point in _pick_points(by_phase(circles_by_phase)):
		_circles.append(DangerCircle.spawn(boss.fx_parent(), point, radius, delay, circle_color))
	if not (await wait(delay)):
		return
	for circle in _circles:
		if is_instance_valid(circle):
			Explosion.spawn(boss, circle.global_position, radius, damage, knockback, HIT_MASK)
			circle.queue_free()
	_circles.clear()
	await wait(recovery)

func cancel() -> void:
	super()
	for circle in _circles:
		if is_instance_valid(circle):
			circle.queue_free()
	_circles.clear()

func _pick_points(count: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var player := boss.get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return points
	_try_add(points, player.global_position)
	var wolf := boss.get_tree().get_first_node_in_group("companion") as Node2D
	if wolf and points.size() < count:
		_try_add(points, wolf.global_position)
	var attempts := 0
	while points.size() < count and attempts < 40:
		attempts += 1
		var offset := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(min_gap, spread)
		_try_add(points, player.global_position + offset)
	return points

# só no chão andável (fora de parede e pilar) e afastado dos outros círculos
func _try_add(points: Array[Vector2], point: Vector2) -> void:
	var map := boss.get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) != 0:
		var snapped := NavigationServer2D.map_get_closest_point(map, point)
		if snapped.distance_to(point) > radius:
			return
		point = snapped
	for other in points:
		if other.distance_to(point) < min_gap:
			return
	points.append(point)
