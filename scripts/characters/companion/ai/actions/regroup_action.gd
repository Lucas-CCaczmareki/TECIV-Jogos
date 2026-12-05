extends WolfAction
class_name RegroupAction

# Reagrupar: segue o jogador (o mesmo seguir de fora de combate). Em combate só roda depois
# do C (chamar): vence tudo (menos a esquiva) até o lobo voltar e ficar um tempo com o jogador.
# No resto do combate o lobo fica na luta (HoldFightAction); quando o combate acaba, a IA
# desliga e o Companion volta a seguir o jogador sozinho.

## Nota enquanto o C manda o lobo ficar com o jogador (vence tudo, menos a esquiva)
@export var recall_score: float = 5.0

func score(brain: WolfBrain) -> float:
	return recall_score if brain.recall_active() else 0.0

func update(brain: WolfBrain, _delta: float) -> bool:
	brain.wolf.ai_follow()
	return true
