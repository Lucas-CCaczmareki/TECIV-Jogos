extends Resource
class_name WolfAction

# Uma ação da IA do lobo (Utility AI, PLAN E9). O WolfBrain pergunta a nota de cada ação
# (score, 0 = impossível) a cada decisão e executa a maior. Cada ação é um .tres em
# resources/wolf_ai/, com os ajustes no Inspector (como as skills em resources/wolf_skills/).
# As ações usam a API "ai_*" do Companion; quem decide quando rodar é o WolfBrain.

## Nome mostrado no overlay de debug
@export var display_name: String = ""
## Peso da ação: multiplica a nota
@export var weight: float = 1.0
## Urgente: a nota é checada a cada frame, não só a cada decision_interval (ex: esquivar,
## que tem uma janela curta pra acontecer)
@export var urgent: bool = false

## Nota desta ação agora (0 = não dá). brain traz o lobo, o jogador, inimigos e ameaças
func score(_brain: WolfBrain) -> float:
	return 0.0

## A ação venceu e começa
func start(_brain: WolfBrain) -> void:
	pass

## Roda a cada frame de física enquanto a ação está ativa. false = terminou
func update(_brain: WolfBrain, _delta: float) -> bool:
	return true

## A ação perdeu (outra venceu, menu abriu, combate acabou...). Limpa o que for dela
func stop(_brain: WolfBrain) -> void:
	pass

## false = outra ação não pode tomar o lugar agora (ex: no meio da mordida ou da esquiva)
func can_interrupt(_brain: WolfBrain) -> bool:
	return true
