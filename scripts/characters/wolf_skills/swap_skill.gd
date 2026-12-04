extends WolfSkill
class_name SwapSkill

# Trocar posição (GDD 09, TDD 08): o protagonista e o lobo trocam de lugar.

func use(wolf: Companion, _target: Node2D) -> bool:
	print("[WolfSkill] Trocar posição (placeholder)") # efeito na E3
	return wolf != null
