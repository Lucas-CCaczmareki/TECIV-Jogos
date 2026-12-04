extends WolfSkill
class_name RestrainSkill

# Restringir inimigos (GDD 09, TDD 08): um inimigo escolhido na mira fica congelado no tempo
# (freeze). Bosses são imunes.

func pick_target(_wolf: Companion, candidate: Node2D) -> Node2D:
	return candidate if candidate is Enemy else null

func use(wolf: Companion, target: Node2D) -> bool:
	print("[WolfSkill] Restringir %s (placeholder)" % target) # efeito na E5
	return wolf != null
