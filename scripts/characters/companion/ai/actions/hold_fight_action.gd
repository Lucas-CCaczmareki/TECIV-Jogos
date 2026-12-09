extends WolfAction
class_name HoldFightAction

# Na luta: a ação "de sobra" em combate (nota mínima), entre uma mordida e outra. O lobo fica
# perto do alvo escolhido (brain.focus_target, a Morder marca). Sem alvo, vai até o inimigo em
# alerta mais perto pra entrar na luta. Nunca volta pro jogador: isso é o C (Reagrupar) ou o
# fim do combate.

## Nota quando nada mais interessa
@export var idle_score: float = 0.1
## Distância (px) que o lobo mantém do alvo entre as mordidas
@export var keep_distance: float = 130.0

func score(_brain: WolfBrain) -> float:
	return idle_score

func update(brain: WolfBrain, _delta: float) -> bool:
	var target: Enemy = brain.focus_target if brain.has_focus() else _closest_enemy(brain)
	if target == null:
		brain.wolf.ai_move_to(brain.wolf_feet()) # ninguém à vista: espera parado
		return true
	var target_feet := brain.feet_of(target)
	if brain.wolf_feet().distance_to(target_feet) > keep_distance:
		brain.wolf.ai_move_to(target_feet, keep_distance)
	else:
		brain.wolf.ai_move_to(brain.wolf_feet()) # perto: espera a próxima mordida
	return true

func _closest_enemy(brain: WolfBrain) -> Enemy:
	var best: Enemy = null
	var best_dist := INF
	var feet := brain.wolf_feet()
	for enemy in brain.reachable_enemies():
		if enemy.state == Enemy.State.FREEZE:
			continue
		var dist := feet.distance_to(brain.feet_of(enemy))
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best
