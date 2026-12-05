extends WolfAction
class_name GuardAction

# Proteger o jogador: um inimigo que tem o jogador como alvo chegou perto dele. O lobo se
# põe entre os dois (e, com a mordida pronta, Morder costuma vencer logo depois).
# Vale mais com o jogador ferido.

## Inimigos até esta distância (px) do jogador contam como perigo
@export var danger_radius: float = 380.0
## Fração do caminho jogador → inimigo onde o lobo para (0 = no jogador, 1 = no inimigo)
@export_range(0.1, 0.9) var block_fraction: float = 0.45
## Com a vida (fração) abaixo disso o lobo não se arrisca (Recuar cuida dele)
@export_range(0.0, 1.0) var low_health: float = 0.3

var _enemy: Enemy

func score(brain: WolfBrain) -> float:
	if brain.health_ratio(brain.wolf) < low_health:
		return 0.0
	_enemy = _closest_to_player(brain)
	if _enemy == null:
		return 0.0
	var dist := brain.player_feet().distance_to(brain.feet_of(_enemy))
	var closeness := 1.0 - dist / danger_radius
	var hurt := lerpf(1.2, 0.6, brain.health_ratio(brain.player)) # jogador ferido: mais urgente
	return weight * closeness * hurt

func update(brain: WolfBrain, _delta: float) -> bool:
	if not is_instance_valid(_enemy) or _enemy.health.health <= 0:
		return false
	var player_feet := brain.player_feet()
	var wanted := player_feet.lerp(brain.feet_of(_enemy), block_fraction)
	var point = brain.nav_point(brain.clamp_to_leash(wanted))
	if point == null:
		return false
	brain.wolf.ai_move_to(point, 10.0)
	return true

func stop(_brain: WolfBrain) -> void:
	_enemy = null

func _closest_to_player(brain: WolfBrain) -> Enemy:
	var best: Enemy = null
	var best_dist := danger_radius
	for enemy in brain.alert_enemies():
		if enemy.target != brain.player:
			continue
		var dist := brain.player_feet().distance_to(brain.feet_of(enemy))
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best
