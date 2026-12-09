extends Resource
class_name DropTable

@export var entries: Array[DropEntry] = []
## Abaixo dessa fração de vida (do jogador ou do lobo, o que estiver pior) os drops com
## low_health_bonus ficam mais comuns, crescendo até a vida chegar a 0
@export_range(0.0, 1.0, 0.05) var low_health_threshold: float = 0.6

## Aperto da dupla: 0 com os dois acima do limite, 1 com alguém quase sem vida
func need_in(tree: SceneTree) -> float:
	var worst := 1.0
	for group in [&"player", &"companion"]:
		var character := tree.get_first_node_in_group(group) as Character
		if character != null and character.health.health > 0:
			worst = minf(worst, 1.0 - ItemData.missing(character))
	if low_health_threshold <= 0.0:
		return 0.0
	return clampf((low_health_threshold - worst) / low_health_threshold, 0.0, 1.0)

func _weight(entry: DropEntry, need: float) -> float:
	return entry.weight * (1.0 + entry.low_health_bonus * need)

func roll(need := 0.0) -> PackedScene:
	# o total weight vai dar o "range" de pesos.
	# [0----------100] esse seria o range, por exemplo
	var total_weight: float = 0.0

	# somamos o peso de cada item, cada item nesse sentido "ocupa" um peso no range
	# ex: <itemA, 10> e <itemB, 90>
	# range [0-A-10------B------100]
	for entry in entries:
		total_weight += _weight(entry, need)

	# se o inimigo n droppa item, retorna nulo (nada)
	if total_weight <= 0.0:
		return null
	
	# escolhe um valor aleatório entre o range.
	# o randf() é um aleatório entre 0.0(0%) e 1.0(100%)
	# que vai dar uma posição de 0 até total_weight na barra
	# O que tem peso maior tem mais posições
	var random_weight := randf() * total_weight

	# esse é o percorrer pra escolher o item, por exemplo, se random_weight = 30
	# [0---A---10---------(30)---B-------10]
	# o 30 ta dentro do range do B (depois do A).
	for entry in entries:
		random_weight -= _weight(entry, need)
		if random_weight < 0.0:
			return entry.pickup_scene
	return null
