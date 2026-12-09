extends WolfAction
class_name FlankAction

# Flanquear: um inimigo está focado no jogador. O lobo vai pro lado oposto do inimigo
# (pelas costas dele), de onde a mordida é segura. Útil contra quem só se defende pela
# frente (Tank, no GDD). Morder vence quando a mordida fica pronta.

## Só flanqueia inimigos até esta distância (px) do jogador
@export var engage_distance: float = 600.0
## Distância (px) atrás do inimigo, do lado oposto ao jogador
@export var behind_distance: float = 90.0
## Com a vida (fração) abaixo disso o lobo não se arrisca
@export_range(0.0, 1.0) var low_health: float = 0.3

var _enemy: Enemy

func score(brain: WolfBrain) -> float:
	if brain.health_ratio(brain.wolf) < low_health:
		return 0.0
	_enemy = _engaged_enemy(brain)
	if _enemy == null:
		return 0.0
	if _flank_point(brain, _enemy) == null:
		return 0.0
	# chegando nas costas dele, fica lá até a mordida ficar pronta. Com o jogador ferido,
	# vale menos (Proteger passa na frente)
	return weight * 0.6 * lerpf(0.5, 1.0, brain.health_ratio(brain.player))

func update(brain: WolfBrain, _delta: float) -> bool:
	if not is_instance_valid(_enemy) or _enemy.health.health <= 0:
		return false
	var point = _flank_point(brain, _enemy)
	if point == null:
		return false
	brain.wolf.ai_move_to(point, 20.0)
	return true

func stop(_brain: WolfBrain) -> void:
	_enemy = null

# o inimigo com o jogador como alvo mais perto do lobo. Tank (escudo na frente) vale mesmo
# mirando o lobo: o único jeito de morder é pelas costas
func _engaged_enemy(brain: WolfBrain) -> Enemy:
	var best: Enemy = null
	var best_dist := INF
	for enemy in brain.reachable_enemies():
		if enemy.target != brain.player and not enemy is Tank:
			continue
		if brain.player_feet().distance_to(brain.feet_of(enemy)) > engage_distance:
			continue
		var dist := brain.wolf_feet().distance_to(brain.feet_of(enemy))
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best

# atrás do inimigo, do lado oposto ao jogador. Se cair em parede ou fora da coleira, tenta
# girando pros lados e mais perto do inimigo (ainda "pelas costas", não na frente dele)
func _flank_point(brain: WolfBrain, enemy: Enemy) -> Variant:
	var enemy_feet := brain.feet_of(enemy)
	var away := (enemy_feet - brain.player_feet()).normalized()
	if enemy is Tank:
		away = -(enemy as Tank).facing # costas = contrário de pra onde o escudo aponta
	if away == Vector2.ZERO:
		return null
	for dist: float in [behind_distance, behind_distance * 0.6]:
		for angle: float in [0.0, 35.0, -35.0, 70.0, -70.0]:
			var wanted := enemy_feet + away.rotated(deg_to_rad(angle)) * dist
			if brain.leash_ratio(wanted) > 1.0:
				continue
			var point = brain.nav_point(wanted, 20.0)
			if point != null:
				return point
	return null
