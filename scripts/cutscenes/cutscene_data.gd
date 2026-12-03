extends Resource
class_name CutsceneData

# Toda cutscene é uma lista de pares imagem e texto (TDD 13). Crie um .tres por cutscene
# (abertura, transições, final, pós-créditos) e passe pra CutsceneScreen.play()
@export var pages: Array[CutscenePage] = []
