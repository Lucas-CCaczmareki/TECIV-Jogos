extends BossAttack

# Zona Congelada (GDD 05, especial da fase 2, continua na 3): manchas no chão prendem balas e as
# devolvem depois de alguns segundos, e deixam lento. O comportamento fica no FrozenZone; aqui
# só escolhe onde elas caem (perto do jogador, no chão andável) e quantas.

## Manchas por fase (fase 1, 2, 3; só entra a partir da 2)
@export var count_by_phase: Array[int] = [2, 2, 3]
@export var radius := 150.0
@export var lifetime := 6.0
## Aviso: a mancha aparece fraca e só depois prende e deixa lento (s)
@export var appear_time := 0.6
@export_range(0.1, 1.0) var slow_mult := 0.5
## Vínculo gasto pelo lobo ao dissipar uma mancha com a mordida
@export var dissipate_cost := 15.0
## Até que distância do jogador caem (px do mundo)
@export var spread := 500.0
@export var min_gap := 330.0
@export var windup := 0.5
@export var recovery := 0.4

@export_group("Balas devolvidas")
@export var return_speed := 380.0
@export var return_damage_cap := 25.0
@export var return_tint := Color(0.6, 0.9, 1.6)
@export_group("")

func _perform() -> void:
	var origin := boss.muzzle_position()
	boss.telegraph(origin, origin, 0.0, windup)
	boss.windup_pose(windup)
	if not (await wait(windup)):
		return
	boss.end_telegraph()
	boss.release_pose()
	var player := boss.get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	for point in _pick_points(player.global_position, by_phase(count_by_phase)):
		var zone := FrozenZone.spawn(boss.fx_parent(), point)
		zone.radius = radius
		zone.lifetime = lifetime
		zone.appear_time = appear_time
		zone.slow_mult = slow_mult
		zone.dissipate_cost = dissipate_cost
		zone.return_speed = return_speed
		zone.return_damage_cap = return_damage_cap
		zone.fire_back = _fire_back
	await wait(recovery)

# a mancha não depende do boss vivo pra devolver: se ele morreu, as balas só somem
func _fire_back(pos: Vector2, angle: float, damage: float) -> void:
	if not is_instance_valid(boss) or not is_inside_tree():
		return
	spawn_bullet(pos - Vector2.RIGHT.rotated(angle) * BULLET_FORWARD, angle, return_speed, damage, 150.0, 4.0, return_tint)

func _pick_points(center: Vector2, count: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var map := boss.get_world_2d().navigation_map
	var attempts := 0
	while points.size() < count and attempts < 40:
		attempts += 1
		# a primeira perto (força a sair do lugar), as outras em volta
		var distance := randf_range(radius * 0.6, radius * 1.2) if points.is_empty() else randf_range(radius, spread)
		var point := center + Vector2.RIGHT.rotated(randf() * TAU) * distance
		if NavigationServer2D.map_get_iteration_id(map) != 0:
			var snapped := NavigationServer2D.map_get_closest_point(map, point)
			if snapped.distance_to(point) > radius * 0.5:
				continue
			point = snapped
		var free := true
		for other in points:
			if other.distance_to(point) < min_gap:
				free = false
				break
		if free:
			points.append(point)
	return points
