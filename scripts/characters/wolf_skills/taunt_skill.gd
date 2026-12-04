extends WolfSkill
class_name TauntSkill

# Atrair inimigos (GDD 09, TDD 08): inimigos num raio, com visão do lobo, passam a mirá-lo
# por tempo limitado (taunt_target).

func use(wolf: Companion, _target: Node2D) -> bool:
	print("[WolfSkill] Atrair (placeholder)") # efeito na E4
	return wolf != null
