class_name Lighting

# Ajudas de iluminação. Num lugar escuro (CanvasModulate da chunk), o que é informação de jogo
# (avisos de ataque, projéteis, barras, prompts) não pode sumir: fica "unshaded", desenhado
# sempre na cor cheia, sem depender de luz. Material compartilhado (um .tres, não vaza ao sair).

const UNSHADED: CanvasItemMaterial = preload("res://resources/materials/unshaded.tres")

## Deixa o item sempre visível no escuro (não troca um material que ele já tenha)
static func unshaded(item: CanvasItem) -> void:
	if item != null and item.material == null:
		item.material = UNSHADED

## Deixa o nó e todos os CanvasItem abaixo dele (inclusive os que entrarem depois) visíveis no escuro
static func unshaded_tree(node: Node) -> void:
	if node is CanvasItem:
		unshaded(node as CanvasItem)
	for child in node.get_children():
		unshaded_tree(child)
	if not node.child_entered_tree.is_connected(unshaded_tree):
		node.child_entered_tree.connect(unshaded_tree)
