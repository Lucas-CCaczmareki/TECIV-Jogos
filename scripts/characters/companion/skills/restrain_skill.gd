extends WolfSkill
class_name RestrainSkill

# Restringir inimigos (GDD 09, TDD 08): um inimigo escolhido na mira fica congelado no tempo
# (Enemy.freeze): não se move nem ataca. Inimigos com restrain_immune (boss) são imunes.

## Quanto tempo (de jogo) o inimigo fica congelado
@export var restrain_duration: float = 4.0

func pick_target(_wolf: Companion, candidate: Node2D) -> Node2D:
	return candidate if candidate is Enemy else null

func check_use(wolf: Companion, target: Node2D) -> String:
	var enemy := target as Enemy
	if enemy != null:
		if enemy.state == Enemy.State.DEAD:
			return "Sem alvo"
		if enemy.restrain_immune:
			return "Imune"
	return super(wolf, target)

func use(wolf: Companion, target: Node2D) -> bool:
	var enemy := target as Enemy
	if enemy == null:
		return false
	wolf.sprite.update_facing(enemy.global_position - wolf.global_position)
	wolf.sprite.play_action("howl", true)
	enemy.freeze(restrain_duration)
	SkillFX.ring(wolf.get_parent(), enemy.global_position, 90.0, Color(0.55, 0.8, 1.0), 0.4)
	SkillFX.burst(wolf.get_parent(), enemy.global_position, Color(0.55, 0.8, 1.0), 18, 90.0)
	return true
