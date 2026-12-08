extends Resource
class_name DialogueData

# Uma conversa (TDD 13): falas em sequência e, opcionalmente, uma pergunta no fim.
# Quem quer conversar emite Events.dialogue_requested(data, tag); a HudManager mostra
# (DialogueScreen) e responde Events.dialogue_finished(tag, escolha).
#
# images: cutscene. A fala i usa images[i] (sem imagem pra ela, fica a anterior).
# Vazio: só a caixa de diálogo, por cima do jogo.

@export var speaker := ""
@export var images: Array[Texture2D] = []
@export_multiline var lines: Array[String] = []
## Pergunta depois das falas ("" = sem escolha)
@export var question := ""
@export var options: PackedStringArray = ["SIM", "NÃO"]
## Pausa o jogo enquanto aberto (dicas rápidas do lobo não pausam)
@export var pause_game := true
## Sem pausar: cada fala some sozinha depois desse tempo (s). 0 = espera o jogador
@export var auto_advance := 0.0
