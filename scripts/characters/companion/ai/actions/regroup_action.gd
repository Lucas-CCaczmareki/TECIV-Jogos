extends WolfAction
class_name RegroupAction

# Reagrupar: segue o jogador (o mesmo seguir de fora de combate). É a ação "de sobra":
# tem uma nota mínima, e cresce quando o lobo chega perto da borda da coleira (tela).
# Depois do C (chamar), vence tudo (menos a esquiva) até o lobo voltar e ficar um tempo com o jogador.

## Nota quando nada mais interessa (o lobo fica com o jogador)
@export var idle_score: float = 0.1
## A partir desta fração da coleira (0 = no jogador, 1 = borda) a nota começa a subir
@export_range(0.0, 1.0) var leash_start: float = 0.6
## Nota enquanto o C manda o lobo ficar com o jogador (vence tudo, menos a esquiva)
@export var recall_score: float = 5.0

func score(brain: WolfBrain) -> float:
	if brain.recall_active():
		return recall_score
	var ratio := brain.leash_ratio(brain.wolf_feet())
	var pull := clampf(inverse_lerp(leash_start, 1.0, ratio), 0.0, 1.0)
	return maxf(idle_score, weight * pull * 2.0) # na borda vence morder/flanquear

func update(brain: WolfBrain, _delta: float) -> bool:
	brain.wolf.ai_follow()
	return true
