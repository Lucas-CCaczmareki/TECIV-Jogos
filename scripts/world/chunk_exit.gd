extends Area2D
class_name ChunkExit

# Gatilho de troca de chunk (TDD 11). Colocar na chunk, em cima da passagem, e configurar
# no Inspector. Só avisa; quem faz a troca é o ChunkManager.
#
# A checagem é por frame (não por body_entered) porque o jogador pode já estar em cima
# do gatilho quando a porta abre.

signal exit_reached(next_chunk: String, message: String)

## Cena da próxima chunk. É um caminho (e não PackedScene) pra uma chunk não carregar a outra
@export_file("*.tscn") var next_chunk: String
## Mensagem curta exibida durante a transição
@export var message := ""
## Opcional: o gatilho só funciona com esta porta aberta
@export var door: Door

var _used := false

func _ready() -> void:
	add_to_group("chunk_exit") # a skill Trocar posição consulta (o jogador não pode cair aqui)

func _physics_process(_delta: float) -> void:
	if _used or (door != null and not door.is_open):
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player"):
			_used = true
			if next_chunk.is_empty():
				push_error("ChunkExit '%s' sem next_chunk." % name)
			else:
				exit_reached.emit(next_chunk, message)
			return
