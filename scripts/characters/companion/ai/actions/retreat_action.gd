extends WolfAction
class_name RetreatAction

# Recuar: com pouca vida o lobo se afasta dos inimigos e fica atrás do jogador
# (vidas conectadas: se o lobo morre, a partida acaba).

## Abaixo desta fração da vida o lobo começa a recuar
@export_range(0.0, 1.0) var low_health: float = 0.35
## Só recua se algum inimigo estiver até esta distância (px) dos pés do lobo
@export var danger_distance: float = 450.0
## Distância (px) atrás do jogador, do lado oposto aos inimigos
@export var behind_distance: float = 140.0

func score(brain: WolfBrain) -> float:
	var hp := brain.health_ratio(brain.wolf)
	if hp >= low_health:
		return 0.0
	var nearest := INF
	for enemy in brain.alert_enemies():
		nearest = minf(nearest, brain.wolf_feet().distance_to(brain.feet_of(enemy)))
	if nearest > danger_distance:
		return 0.0
	# quanto menos vida, mais urgente (de 0,6 a 1 × peso)
	return weight * lerpf(1.0, 0.6, hp / low_health)

func update(brain: WolfBrain, _delta: float) -> bool:
	var enemies := brain.alert_enemies()
	if enemies.is_empty():
		return false
	var center := Vector2.ZERO
	for enemy in enemies:
		center += brain.feet_of(enemy)
	center /= enemies.size()
	var away := (brain.player_feet() - center).normalized()
	if away == Vector2.ZERO:
		away = Vector2.DOWN
	var wanted := brain.clamp_to_leash(brain.player_feet() + away * behind_distance)
	var point = brain.nav_point(wanted)
	if point == null:
		brain.wolf.ai_follow() # sem lugar atrás: fica com o jogador
	else:
		brain.wolf.ai_move_to(point)
	return true
