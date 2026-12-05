extends StaticBody2D
# barreira que segura o jogador e deixa o lobo passar. Fica na layer world (TDD) e a diferença
# vem de uma exceção de colisão com o companion


func _ready() -> void:
	add_to_group("player_barriers") # o bake da navegação ignora este grupo
	# o lobo pode já existir (veio de outra chunk) ou nascer depois (encontro no Chunk1)
	for companion in get_tree().get_nodes_in_group("companion"):
		_let_pass(companion)
	get_tree().node_added.connect(_let_pass)


# a chunk saiu (troca de mapa ou respawn): o lobo não pode ficar com exceção pra um corpo liberado,
# nem a barreira velha pegar o lobo novo antes de ser apagada
func _exit_tree() -> void:
	get_tree().node_added.disconnect(_let_pass)
	for companion in get_tree().get_nodes_in_group("companion"):
		companion.remove_collision_exception_with(self)


func _let_pass(node: Node) -> void:
	if node is PhysicsBody2D and node.is_in_group("companion"):
		node.add_collision_exception_with(self)
