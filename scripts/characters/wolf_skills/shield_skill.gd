extends WolfSkill
class_name ShieldSkill

# Proteger aliados (GDD 09, TDD 08): uma barreira no protagonista e outra no lobo.

func use(wolf: Companion, _target: Node2D) -> bool:
	print("[WolfSkill] Proteger (placeholder)") # efeito na E6
	return wolf != null
